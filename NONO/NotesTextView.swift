import SwiftUI
import UIKit

struct NotesTextView: UIViewRepresentable {
    let text: String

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
        guard textView.text != text else { return }
        textView.attributedText = styledText(text)
    }

    private func styledText(_ text: String) -> NSAttributedString {
        let result = NSMutableAttributedString(string: text)
        let fullRange = NSRange(text.startIndex..., in: text)
        result.addAttribute(.font, value: UIFont.preferredFont(forTextStyle: .body), range: fullRange)
        result.addAttribute(.foregroundColor, value: UIColor.label, range: fullRange)

        return result
    }
}
