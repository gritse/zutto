//
//  MessageTextView.swift
//  Zutto
//

import UIKit

/// The text view of the field for a message: plain text in the body's font, without room
/// around it, that scrolls once it has more lines than the field shows.
final class MessageTextView: UITextView {
    /// How many lines the field grows to.
    static let lineLimit = 5

    /// What the field says while it is empty, for VoiceOver: what is seen of it is not the
    /// text view's.
    var prompt = ""

    /// Has the keyboard for a moment in this view's place (`endWriting`). Nothing is written
    /// into it.
    private let standIn = UITextView()

    /// Whether it takes no keyboard now. Giving it up is not enough for a view that goes out
    /// of sight: SwiftUI, as it takes the touches from the views above it, has UIKit give the
    /// keyboard back in the same turn.
    var keepsKeyboardAway = false

    /// Called when the view came into a window, before which it can have no keyboard.
    var onWindow: () -> Void = {}

    init() {
        super.init(frame: .zero, textContainer: nil)

        backgroundColor = .clear
        font = .preferredFont(forTextStyle: .body)
        adjustsFontForContentSizeCategory = true
        textContainerInset = .zero
        textContainer.lineFragmentPadding = 0
        alwaysBounceVertical = false
        accessibilityLabel = String(localized: "Message")

        standIn.alpha = 0
        standIn.isUserInteractionEnabled = false
        standIn.isAccessibilityElement = false
        standIn.accessibilityElementsHidden = true
        addSubview(standIn)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("not made from a file")
    }

    override var accessibilityValue: String? {
        get { text.isEmpty ? prompt : super.accessibilityValue }
        set { super.accessibilityValue = newValue }
    }

    override var canBecomeFirstResponder: Bool {
        !keepsKeyboardAway && super.canBecomeFirstResponder
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()

        if window != nil {
            onWindow()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        // A new line is scrolled to before the field has grown for it.
        if contentSize.height <= bounds.height + 1, contentOffset.y != 0 {
            contentOffset.y = 0
        }
    }

    /// The height of its text in a width, with as many lines as the field shows at most.
    func height(in width: CGFloat) -> CGFloat {
        let all = sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        let line = font.map { $0.lineHeight + $0.leading } ?? 0

        return min(all, (line * CGFloat(Self.lineLimit)).rounded(.up))
    }

    /// Ends what is being written, as giving up the keyboard does: a word that is only
    /// proposed is confirmed, a correction and one still underlined alike, and a dictation is
    /// over. The view has no keyboard after it, until `becomeFirstResponder`.
    ///
    /// The keyboard goes to another view and not away: a view that gives it up and takes it
    /// back in the same turn has it move down and up again.
    func endWriting() {
        if isFirstResponder, !standIn.becomeFirstResponder() {
            _ = resignFirstResponder()
        }
    }

    /// Prose is corrected as anywhere, and a command never: not in its quotes either, which a
    /// shell reads only as they are typed.
    func write(prose isProse: Bool) {
        let correction: UITextAutocorrectionType = isProse ? .yes : .no

        guard autocorrectionType != correction else {
            return
        }

        // The keyboard looks the same for both, so that nothing of it changes in that moment.
        for view in [self, standIn] {
            view.autocorrectionType = correction
            view.autocapitalizationType = isProse ? .sentences : .none
            view.smartQuotesType = isProse ? .default : .no
            view.smartDashesType = isProse ? .default : .no
            view.smartInsertDeleteType = isProse ? .default : .no
        }

        if isFirstResponder {
            reloadInputViews()
        }
    }
}
