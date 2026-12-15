import Testing
import UIKit
@testable import NONO

struct NONOTests {
    @Test func summarizesOnlyRemovedDuplicates() {
        let alice = "https://x.com/alice"
        let bob = "https://x.com/bob"
        #expect(LinkProcessor.organize(alice).countSummary() == "1 link")
        #expect(LinkProcessor.organize("\(alice)\n\(bob)").countSummary() == "2 links")
        let pair = LinkProcessor.organize("\(alice)\n\(alice)?s=21")
        #expect(pair.countSummary() == "1 link · 1 duplicate removed")
        let batch = LinkProcessor.organize("\(alice)\n\(bob)\n\(alice)\n\(bob)?utm_source=share")
        #expect(batch.countSummary() == "2 links · 2 duplicates removed")
        #expect(batch.countSummary(separator: "\n") == "2 links\n2 duplicates removed")
    }

    @MainActor
    @Test func stylesPreviewWithoutChangingPlainText() throws {
        let result = LinkProcessor.organize("📚 收藏\nhttps://x.com/9\nhttps://x.com/álîce")
        let traits = UITraitCollection(preferredContentSizeCategory: .large)
        let preview = NotesTextView.styledText(result, traits: traits)
        #expect(preview.string == "📚 收藏\nA\nhttps://x.com/álîce\n#\nhttps://x.com/9")
        #expect(preview.string == result.text)
        let title = try #require(result.titleRange)
        let source = preview.string as NSString
        #expect(source.substring(with: title) == "📚 收藏")
        #expect(result.sectionRanges.map { source.substring(with: $0) } == ["A", "#"])
        let titleFont = try #require(preview.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
        let urlIndex = source.range(of: "https").location
        let bodyFont = try #require(preview.attribute(.font, at: urlIndex, effectiveRange: nil) as? UIFont)
        #expect(titleFont.pointSize > bodyFont.pointSize)
        for range in result.sectionRanges {
            let font = try #require(preview.attribute(.font, at: range.location, effectiveRange: nil) as? UIFont)
            #expect(font.fontDescriptor.symbolicTraits.contains(.traitBold))
            let style = try #require(preview.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle)
            #expect(style.paragraphSpacingBefore > 0)
        }
    }

    @Test func processesLargeListsWithCounts() async {
        let links = (1...1000).reversed().map { "https://x.com/user\($0)" }
        let input = (links + links.map { $0 + "?s=21" }).joined(separator: "\n")
        let result = await LinkProcessor.process(input)
        #expect(result.originalCount == 2000)
        #expect(result.linkCount == 1000)
        #expect(result.duplicateCount == 1000)
        #expect(result.text == "U\n" + links.reversed().joined(separator: "\n"))
    }

    @Test func sortsNumbersNaturallyAndBreaksTiesByHostThenURL() {
        let urls = [
            "https://z.example/alice1",
            "https://a.example/A_lice2#one",
            "https://a.example/A_lice2#two",
            "http://z.example/alice2",
            "https://a.example/alice10"
        ]
        let expected = (["A"] + urls).joined(separator: "\n")
        for offset in urls.indices {
            let rotated = urls.dropFirst(offset) + urls.prefix(offset)
            #expect(LinkProcessor.organize(rotated.joined(separator: "\n")).text == expected)
        }
    }

    @Test(arguments: [
        "https://x.com/alice?s=21\nhttps://x.com/9lives\nhttps://x.com/alice",
        "https://x.com/10\nhttps://x.com/2",
        "My links\nhttps://example.com/中文",
        "A\nA\nhttps://x.com/alice"
    ])
    func repeatedOrganizationPreservesOutput(_ input: String) {
        let result = LinkProcessor.organize(input).text
        #expect(LinkProcessor.organize(result).text == result)
    }

    @Test(arguments: ["", "   ", "My notes", "Meeting tomorrow\nCall Alex", "Title\nhttps:///alice"])
    func producesNoCopyableTextWithoutLinks(_ input: String) {
        #expect(LinkProcessor.organize(input).text.isEmpty)
    }


    @Test func groupsAccentedLettersWithoutDiacritics() {
        for name in ["哎我黑切讷", "Ā", "á", "ǎ", "à", "A\u{0304}"] {
            let url = "https://my.erohere.art/search/\(name)"
            #expect(LinkProcessor.organize(url).text == "A\n\(url)")
        }
        for (name, section) in [("Émile", "E"), ("ǚ", "U"), ("Žan", "Z")] {
            let url = "https://example.com/\(name)"
            #expect(LinkProcessor.organize(url).text == "\(section)\n\(url)")
        }
        let input = "https://example.com/áb\nhttps://example.com/aa\nhttps://example.com/ac"
        #expect(LinkProcessor.organize(input).text == "A\nhttps://example.com/aa\nhttps://example.com/áb\nhttps://example.com/ac")
    }

    @Test func recognizesIwaraVideoProfilesWithoutSchemes() {
        let input = """
        www.iwara.tv/profile/fddjjk/videos
        www.iwara.tv/profile/chouketu/videos
        www.iwara.tv/profile/qinzhen78/videos
        www.iwara.tv/profile/sayumi7/videos
        www.iwara.tv/profile/namijisu123/videos
        www.iwara.tv/profile/fearess/videos
        """
        #expect(LinkProcessor.organize(input).text == """
        C
        https://www.iwara.tv/profile/chouketu/videos
        F
        https://www.iwara.tv/profile/fddjjk/videos
        https://www.iwara.tv/profile/fearess/videos
        N
        https://www.iwara.tv/profile/namijisu123/videos
        Q
        https://www.iwara.tv/profile/qinzhen78/videos
        S
        https://www.iwara.tv/profile/sayumi7/videos
        """)
        #expect(LinkProcessor.organize(input).linkCount == 6)
    }

    @Test func cleansAndDeduplicatesIwaraProfiles() {
        for host in ["iwara.tv", "www.iwara.tv"] {
            let url = "https://\(host)/profile/alice/videos/#top"
            let input = "Creators\n[alice](\(host)/profile/alice/videos/?utm_source=share#top)\n\(url)"
            #expect(LinkProcessor.organize(input).text == "Creators\nA\n\(url)")
            #expect(LinkProcessor.organize(input).linkCount == 1)
            #expect(LinkProcessor.organize("http://\(host)/profile/bob/videos").text == "B\nhttp://\(host)/profile/bob/videos")
        }
        #expect(LinkProcessor.organize("fakeiwara.tv/profile/alice/videos user@iwara.tv/profile/alice/videos").linkCount == 0)
    }

    @Test func recognizesPixivProfilesWithLanguagePrefixes() {
        let input = """
        https://www.pixiv.net/en/users/94295754
        https://pixiv.net/users/100
        https://www.pixiv.net/zh/users/200
        """
        #expect(LinkProcessor.organize(input).text == """
        #
        https://pixiv.net/users/100
        https://www.pixiv.net/zh/users/200
        https://www.pixiv.net/en/users/94295754
        """)
    }

    @Test func recognizesHanimeSearchValue() {
        #expect(LinkProcessor.organize("https://hanime1.me/search?query=123").text == "#\nhttps://hanime1.me/search?query=123")
    }

    @Test func recognizes18ComicSearchUsername() {
        for host in ["18comic.vip", "www.18comic.vip"] {
            for path in ["/search/photos", "/search/photos/"] {
                let url = "https://\(host)\(path)?search_query=Kawagawa&page=2"
                #expect(LinkProcessor.organize(url).text == "K\n\(url)")
            }
        }
        let url = "https://18comic.vip/search/photos?search_query=Kawagawa"
        #expect(LinkProcessor.organize(url).text == "K\n\(url)")
        #expect(LinkProcessor.organize("https://18comic.vip/search/photos?search_query=").text.hasPrefix("S\n"))
    }

    @Test func recognizesErohereSearchPath() {
        let input = """
        my.erohere.art/search/Walkure
        my.erohere.art/search/kouun
        https://my.erohere.art/search/Walkure
        """
        #expect(LinkProcessor.organize(input).linkCount == 2)
        #expect(LinkProcessor.organize(input).text == """
        K
        https://my.erohere.art/search/kouun
        W
        https://my.erohere.art/search/Walkure
        """)
        for term in ["萝莉病", "%E8%90%9D%E8%8E%89%E7%97%85"] {
            let url = "https://my.erohere.eu/search/\(term)"
            #expect(LinkProcessor.organize(url).text == "L\nhttps://my.erohere.eu/search/萝莉病")
        }
        let url = "https://my.erohere.eu/search/Alice/?page=2"
        #expect(LinkProcessor.organize(url).text == "A\n\(url)")
        #expect(LinkProcessor.organize("https://my.erohere.eu/search/").text == "S\nhttps://my.erohere.eu/search/")
    }

    @Test func infersUnknownSiteQueryIdentifiers() {
        for query in ["uid=alice", "user_id=alice&page=2", "username=alice", "q=alice", "creator=alice", "page=2&creator=alice"] {
            let url = "https://example.com/search?\(query)"
            #expect(LinkProcessor.organize(url).text == "A\n\(url)")
        }
        let url = "https://example.com/?page=2&uid=alice&id=zebra"
        #expect(LinkProcessor.organize(url).text == "A\n\(url)")
    }

    @Test func avoidsIncidentalAndAmbiguousParameters() {
        for query in ["page=2", "uid=&page=2", "creator=alice&category=zebra", "utm_source=alice&page=2"] {
            let result = LinkProcessor.organize("https://example.com/search?\(query)").text
            #expect(result.hasPrefix("S\n"))
        }
        #expect(LinkProcessor.organize("https://x.com/bob?ref=alice").text.hasPrefix("B\n"))
    }

    @Test func decodesQueryValuesOnceAndPreservesURL() {
        let url = "https://example.com/profile?username=%61lice%26bob%3D1&page=2"
        #expect(LinkProcessor.organize(url).text == "A\nhttps://example.com/profile?username=alice%26bob%3D1&page=2")
        #expect(LinkProcessor.organize("\(url)&utm_source=share\n\(url)").linkCount == 1)
    }

    @Test func cleansTrackingParametersAndSortsByUsername() async throws {
        let input = """
        https://x.com/ashkillash?s=21
        https://x.com/aliduomu
        https://x.com/alchehehe
        https://x.com/amukeer?s=21
        """

        #expect(LinkProcessor.organize(input).text == """
        A
        https://x.com/alchehehe
        https://x.com/aliduomu
        https://x.com/amukeer
        https://x.com/ashkillash
        """)
    }

    @Test func removesShareParameterOnlyOnX() {
        for host in ["x.com", "www.x.com", "mobile.x.com"] {
            let url = "https://\(host)/alice"
            #expect(LinkProcessor.organize("\(url)?s=21&lang=en#media").text == "A\n\(url)?lang=en#media")
        }
        for host in ["example.com", "notx.com", "x.com.example.org"] {
            let url = "https://\(host)/?s=apple"
            #expect(LinkProcessor.organize("\(url)&utm_source=share").text == "A\n\(url)")
        }
    }

    @Test func preservesDistinctFragmentsAndSearchTerms() {
        let base = "https://example.com/article"
        let urls = [base, "\(base)#chapter-3", "\(base)#/user/alice", "\(base)?s=one", "\(base)?s=two"]
        let input = urls.joined(separator: "\n")
        #expect(LinkProcessor.organize(input).linkCount == urls.count)
        let output = LinkProcessor.organize(input).text.split(separator: "\n").map(String.init)
        #expect(Set(urls).isSubset(of: output))
    }

    @Test func removesCommonTrackingValuesAndDuplicates() async throws {
        let input = "https://instagram.com/Example?utm_source=share&fbclid=123\nhttps://instagram.com/Example"
        #expect(LinkProcessor.organize(input).text == "E\nhttps://instagram.com/Example")
    }

    @Test func sortsSupportedProfileTemplatesByTheirActualIdentifiers() async throws {
        let input = """
        https://nhentai.net/artist/zebra/
        https://pixiv.net/users/200
        https://weibo.com/n/alpha
        https://space.bilibili.com/100
        https://youtube.com/@beta
        https://weibo.com/u/300
        https://nhentai.net/artist/able/
        """

        #expect(LinkProcessor.organize(input).text == """
        A
        https://nhentai.net/artist/able/
        https://weibo.com/n/alpha
        B
        https://youtube.com/@beta
        Z
        https://nhentai.net/artist/zebra/
        #
        https://space.bilibili.com/100
        https://pixiv.net/users/200
        https://weibo.com/u/300
        """)
    }

    @Test func keepsANotesTitleAndDoesNotCountItAsALink() async throws {
        let input = "My social list\nhttps://x.com/zebra?s=21\nhttps://x.com/able"

        #expect(LinkProcessor.organize(input).text == "My social list\nA\nhttps://x.com/able\nZ\nhttps://x.com/zebra")
        #expect(LinkProcessor.organize(input).linkCount == 2)
    }

    @Test func groupsNumbersUnderscoresAndChineseNamesCorrectly() async throws {
        let input = """
        https://x.com/a_b
        https://x.com/aa
        https://x.com/9lives
        https://weibo.com/n/中文
        """

        #expect(LinkProcessor.organize(input).text == """
        A
        https://x.com/aa
        https://x.com/a_b
        Z
        https://weibo.com/n/中文
        #
        https://x.com/9lives
        """)
    }

    @Test func displaysUTF8WithoutChangingURLSeparators() {
        let encoded = "https://example.com/search?query=%E4%B8%AD%E6%96%87%26%3D%23%2F%20%25&name=%E6%B5%8B%E8%AF%95"
        let readable = "https://example.com/search?query=中文%26%3D%23/%20%25&name=测试"
        #expect(LinkProcessor.organize(encoded).text == "Z\n\(readable)")
        #expect(LinkProcessor.organize("\(encoded)\n\(readable)").linkCount == 1)
        #expect(LinkProcessor.organize(readable).text == "Z\n\(readable)")
    }

    @Test func preservesEscapedUnicodeWhitespaceAndLiteralPercentEncoding() {
        let url = "https://example.com/中文%C2%A0名字%25E4%25B8%25AD"
        #expect(LinkProcessor.organize(url).text == "Z\n\(url)")
    }

}
