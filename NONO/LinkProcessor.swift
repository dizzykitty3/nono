import Foundation

enum LinkProcessor {
    nonisolated private static let trackingKeys: Set<String> = [
        "fbclid", "gclid", "dclid", "igshid", "mc_cid", "mc_eid"
    ]

    nonisolated struct OrganizationResult: Sendable {
        let text: String
        let titleRange: NSRange?
        let sectionRanges: [NSRange]
        let linkCount: Int
        let originalCount: Int
        var duplicateCount: Int { originalCount - linkCount }
    }

    nonisolated private static let linkExpression = try! NSRegularExpression(
        pattern: #"(?i)https?://[^\s<>\]\)]+|(?<![\w/@.:-])(?:(?:www\.)?iwara\.tv/profile/|my\.erohere\.(?:art|eu)/search/)[^\s<>\]\)]+"#
    )
    nonisolated private static let unicodeExpression = try! NSRegularExpression(
        pattern: #"(?i)(?:%[CD][0-9A-F]%[89AB][0-9A-F]|%E[0-9A-F](?:%[89AB][0-9A-F]){2}|%F[0-4](?:%[89AB][0-9A-F]){3})"#
    )
    nonisolated private static let asciiURLCharacters = CharacterSet(charactersIn: "\u{21}"..."\u{7E}")

    @concurrent
    static func process(_ input: String) async -> OrganizationResult {
        organize(input)
    }

    nonisolated static func organize(_ input: String) -> OrganizationResult {
        let source = input as NSString
        var seen = Set<String>()
        var unique = [Link]()
        var originalCount = 0
        linkExpression.enumerateMatches(in: input, range: NSRange(location: 0, length: source.length)) { match, _, _ in
            guard let match, let link = clean(source.substring(with: match.range)) else { return }
            originalCount += 1
            if seen.insert(link.url).inserted { unique.append(link) }
        }
        guard !unique.isEmpty else {
            return OrganizationResult(text: "", titleRange: nil, sectionRanges: [], linkCount: 0, originalCount: 0)
        }
        let locale = Locale.current
        let organizedLinks = unique
            .sorted { lhs, rhs in
                let order = lhs.sortKey.compare(rhs.sortKey, options: [.caseInsensitive, .numeric], locale: locale)
                if order != .orderedSame { return order == .orderedAscending }
                if lhs.host != rhs.host { return lhs.host < rhs.host }
                return lhs.url < rhs.url
            }
        let sections = Dictionary(grouping: organizedLinks, by: \.sectionTitle)
        let headings = sections
            .keys
            .sorted { lhs, rhs in
                if lhs == "#" { return false }
                if rhs == "#" { return true }
                return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
            }

        var text = ""
        var sectionRanges = [NSRange]()
        for heading in headings {
            if !text.isEmpty { text.append("\n") }
            sectionRanges.append(NSRange(location: text.utf16.count, length: heading.utf16.count))
            text.append(heading)
            for link in sections[heading] ?? [] {
                text.append("\n")
                text.append(link.url)
            }
        }

        // A previously organized list can start with a section heading instead of a title.
        var titleRange: NSRange?
        if let title = notesTitle(in: input), input.trimmingCharacters(in: .newlines) != text {
            let length = title.utf16.count
            titleRange = NSRange(location: 0, length: length)
            text = "\(title)\n\(text)"
            for index in sectionRanges.indices {
                sectionRanges[index].location += length + 1
            }
        }
        return OrganizationResult(
            text: text, titleRange: titleRange, sectionRanges: sectionRanges,
            linkCount: unique.count, originalCount: originalCount
        )
    }

    nonisolated private static func notesTitle(in input: String) -> String? {
        let title = String(input.prefix { $0 != "\n" })
        guard !title.isEmpty else { return nil }
        let range = NSRange(title.startIndex..., in: title)
        return linkExpression.firstMatch(in: title, range: range) == nil ? title : nil
    }

    nonisolated private static func clean(_ rawURL: String) -> Link? {
        let rawURL = rawURL.contains("://") ? rawURL : "https://" + rawURL
        // Encode Unicode before parsing so existing percent escapes are not encoded twice.
        guard let encodedURL = rawURL.addingPercentEncoding(withAllowedCharacters: asciiURLCharacters),
              var components = URLComponents(string: encodedURL),
              let host = components.host, !host.isEmpty else { return nil }

        let isX = ["x.com", "www.x.com", "mobile.x.com"].contains(host.lowercased())
        components.queryItems = components.queryItems?.filter { item in
            let key = item.name.lowercased()
            return !trackingKeys.contains(key) && !key.hasPrefix("utm_") && !(isX && item.name == "s")
        }
        if components.queryItems?.isEmpty == true {
            components.queryItems = nil
        }

        guard let cleanedURL = components.url?.absoluteString else { return nil }
        let identifier = queryIdentifier(host: host, path: components.path, items: components.queryItems ?? [])
            ?? profileIdentifier(host: host, path: components.path)
            ?? host.lowercased()
        let sortKey = normalizedSortKey(for: identifier)
        return Link(url: readableURL(cleanedURL), host: host.lowercased(), sortKey: sortKey, sectionTitle: sectionTitle(for: sortKey))
    }

    nonisolated private static func readableURL(_ url: String) -> String {
        // Decode only UTF-8 non-ASCII bytes; escaped URL delimiters must stay escaped.
        guard url.utf8.contains(0x25) else { return url }
        var result = url
        let matches = unicodeExpression.matches(in: url, range: NSRange(url.startIndex..., in: url))
        for match in matches.reversed() {
            guard let range = Range(match.range, in: result),
                  let decoded = String(result[range]).removingPercentEncoding,
                  decoded.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil else {
                continue
            }
            result.replaceSubrange(range, with: decoded)
        }
        return result
    }

    nonisolated private static func normalizedSortKey(for identifier: String) -> String {
        let withoutUnderscores = identifier.replacingOccurrences(of: "_", with: "")
        let key = withoutUnderscores.isEmpty ? identifier : withoutUnderscores
        if key.utf8.allSatisfy({ $0 < 128 }) { return key }
        let latinKey = key.applyingTransform(.toLatin, reverse: false) ?? key
        return latinKey.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
    }

    nonisolated private static func queryIdentifier(host: String, path: String, items: [URLQueryItem]) -> String? {
        guard !items.isEmpty else { return nil }
        // URLComponents handles separators and percent decoding without splitting encoded values.
        let candidates = items.compactMap { item -> (key: String, value: String)? in
            guard let value = item.value?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty else { return nil }
            return (item.name.lowercased(), value)
        }
        let normalizedHost = host.lowercased().hasPrefix("www.")
            ? String(host.lowercased().dropFirst(4)) : host.lowercased()
        if normalizedHost == "18comic.vip", path == "/search/photos" || path == "/search/photos/",
           let value = candidates.first(where: { $0.key == "search_query" })?.value {
            return value
        }
        if normalizedHost == "hanime1.me", path == "/search" || path == "/search/",
           let value = candidates.first(where: { $0.key == "query" })?.value {
            return value
        }

        for key in ["user_id", "userid", "uid", "username", "user", "member_id", "memberid", "profile_id", "profileid", "account", "id"] {
            if let value = candidates.first(where: { $0.key == key })?.value { return value }
        }

        // Keep existing profile paths authoritative when only incidental parameters remain.
        let segments = path.split(separator: "/")
        let genericPaths: Set<String> = ["search", "user", "users", "profile", "member", "account", "index", "index.php", "user.php", "profile.php", "member.php", "search.php"]
        guard segments.isEmpty || (segments.count == 1 && genericPaths.contains(String(segments[0]).lowercased())) else {
            return nil
        }
        for key in ["query", "q", "keyword", "keywords", "search"] {
            if let value = candidates.first(where: { $0.key == key })?.value { return value }
        }
        let incidentalKeys: Set<String> = ["page", "p", "limit", "offset", "sort", "order", "lang", "locale", "ref", "source", "redirect", "redirect_uri", "return", "return_to", "token", "access_token", "session"]
        let remaining = candidates.filter { !incidentalKeys.contains($0.key) }
        return remaining.count == 1 ? remaining[0].value : nil
    }

    nonisolated private static func sectionTitle(for sortKey: String) -> String {
        guard let first = sortKey.first else { return "#" }
        if first.isNumber { return "#" }
        guard let firstLetter = sortKey.first(where: \.isLetter) else { return "#" }
        let title = String(firstLetter).uppercased()
        guard title.count == 1, let scalar = title.unicodeScalars.first,
              (65...90).contains(scalar.value) else { return "#" }
        return title
    }

    nonisolated private static func profileIdentifier(host: String, path: String) -> String? {
        let normalizedHost = host.lowercased().hasPrefix("www.")
            ? String(host.lowercased().dropFirst(4))
            : host.lowercased()
        let segments = path.split(separator: "/").map(String.init)
        guard let first = segments.first else { return nil }

        let identifier: String?
        switch normalizedHost {
        case "iwara.tv":
            identifier = first == "profile" ? segments.dropFirst().first : first
        case "my.erohere.art", "my.erohere.eu":
            identifier = first == "search" ? segments.dropFirst().first ?? first : first
        case "nhentai.net":
            identifier = first == "artist" ? segments.dropFirst().first : first
        case "pixiv.net":
            if first == "users" {
                identifier = segments.dropFirst().first
            } else if segments.count >= 3, segments[1] == "users" {
                // Pixiv profile links can include a language prefix, such as /en/users/123.
                identifier = segments[2]
            } else {
                identifier = first
            }
        case "weibo.com":
            identifier = (first == "n" || first == "u") ? segments.dropFirst().first : first
        default:
            identifier = first
        }

        guard let identifier, !identifier.isEmpty else { return nil }
        return identifier.removingPercentEncoding ?? identifier
    }

    private struct Link {
        let url: String
        let host: String
        let sortKey: String
        let sectionTitle: String
    }
}
