import SwiftUI
import UIKit

struct NotesTextView: UIViewRepresentable {
    let result: LinkProcessor.OrganizationResult?

    final class Coordinator {
        var sizeCategory: ContentSizeCategory?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.backgroundColor = .clear
        textView.isEditable = false
        textView.isScrollEnabled = true
        textView.alwaysBounceVertical = true
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.adjustsFontForContentSizeCategory = true
        textView.font = UIFont.preferredFont(forTextStyle: .body)
        textView.textColor = .label
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        let size = context.environment.sizeCategory
        guard context.coordinator.sizeCategory != size || textView.text != (result?.text ?? "") else { return }
        context.coordinator.sizeCategory = size
        textView.attributedText = result.map { Self.styledText($0, traits: textView.traitCollection) }
    }

    static func styledText(_ result: LinkProcessor.OrganizationResult, traits: UITraitCollection) -> NSAttributedString {
        let text = NSMutableAttributedString(string: result.text, attributes: [
            .font: UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits),
            .foregroundColor: UIColor.label
        ])
        if let range = result.titleRange {
            let title = UIFont.preferredFont(forTextStyle: .title2, compatibleWith: traits)
            text.addAttribute(.font, value: title, range: range)
        }

        let heading = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: traits)
        for range in result.sectionRanges {
            let style = NSMutableParagraphStyle()
            style.paragraphSpacingBefore = range.location == 0 ? 0 : heading.lineHeight * 0.65
            style.paragraphSpacing = heading.lineHeight * 0.2
            text.addAttributes([.font: heading, .paragraphStyle: style], range: range)
        }
        return text
    }
}
