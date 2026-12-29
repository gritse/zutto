//
//  MessageTextView.swift
//  Zutto
//

import UIKit
import ZuttoTerminal

/// The text view of the field for a message: plain text in the body's font, without room
/// around it, that scrolls once it has more lines than the field shows.
class MessageTextView: UITextView, UITextViewDelegate {
    /// How many lines the field grows to.
    static let lineLimit = 5

    /// A text of so many characters fills them in any width, and is not measured: that lays
    /// out all of it, at each letter.
    private static let longText = 2000

    /// The text as the view and what it is written into agreed on last.
    var known = ""

    /// What the field says while it is empty, for VoiceOver: what is seen of it is not the
    /// text view's.
    var prompt = ""

    /// Whether what is in it cannot be changed now, and is grey. Its colour is set only then:
    /// it is given to the whole text, also to a word that is being composed.
    var isLocked = false {
        didSet {
            if isLocked != oldValue {
                textColor = isLocked ? .secondaryLabel : .label
            }
        }
    }

    /// Has the keyboard for a moment in this view's place (`endWriting`). What the system
    /// writes into it all the same, as the end of a dictation, is this view's.
    let standIn = UITextView()

    /// Whether it takes no keyboard now. Giving it up is not enough for a view that goes out
    /// of sight: SwiftUI, as it takes the touches from the views above it, has UIKit give the
    /// keyboard back in the same turn.
    var keepsKeyboardAway = false

    /// Called when the view came into a window, before which it can have no keyboard.
    var onWindow: () -> Void = {}

    init() {
        super.init(frame: .zero, textContainer: nil)

        backgroundColor = .clear
        textColor = .label
        font = .preferredFont(forTextStyle: .body)
        adjustsFontForContentSizeCategory = true
        textContainerInset = .zero
        textContainer.lineFragmentPadding = 0
        alwaysBounceVertical = false
        accessibilityLabel = String(localized: "Message")

        standIn.delegate = self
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

            // A cover may have had the whole page out of the window meanwhile.
            if !owesItself.isEmpty {
                settle()
            }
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
        let line = font.map { $0.lineHeight + $0.leading } ?? 0
        let most = (line * CGFloat(Self.lineLimit)).rounded(.up)

        guard textStorage.length < Self.longText else {
            return most
        }

        return min(sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height, most)
    }

    /// Puts another text in the place of what was written, which no undoing brings back. A
    /// word that is still proposed is none any more, also when the text is the same.
    func replace(with other: String) {
        known = other

        guard text != other || markedTextRange != nil else {
            return
        }

        // Whoever hears of changes hears of none: ending a mark tells of the text there was,
        // which would be written into the message again that it was just sent with.
        let listener = delegate

        delegate = nil

        // Setting a text ends no mark. Whoever wants the text there is has read it by now.
        if markedTextRange != nil {
            unmarkText()
        }

        text = other
        undoManager?.removeAllActions()
        delegate = listener
    }

    /// Ends what is being written, as giving up the keyboard does: a correction that is
    /// offered and a dictation. A word that is still underlined stays so and is in the text
    /// as it stands, until `replace`. The view has no keyboard after it, until
    /// `goOnWriting`.
    ///
    /// The keyboard goes to another view and not away: a view that gives it up and takes it
    /// back in the same turn has it move down and up again.
    func endWriting() {
        if isFirstResponder, !standIn.becomeFirstResponder() {
            _ = resignFirstResponder()
        }
    }

    /// The other end of `endWriting`: the keyboard is this view's again, or nobody's.
    func goOnWriting() {
        if !becomeFirstResponder() {
            _ = standIn.resignFirstResponder()
        }
    }

    // MARK: What is written into the stand-in

    func textViewDidChange(_ view: UITextView) {
        // A word that is only proposed is not all of it yet.
        if view === standIn, standIn.markedTextRange == nil {
            takeOver()
        }
    }

    func textViewDidEndEditing(_ view: UITextView) {
        if view === standIn {
            takeOver()
        }
    }

    private func takeOver() {
        guard let strayed = standIn.text, !strayed.isEmpty else {
            return
        }

        standIn.text = ""
        insertText(strayed)
    }

    /// Prose is corrected as the person has it in Settings, and a command never: not in its
    /// quotes either, which a shell reads only as they are typed.
    func write(prose isProse: Bool) {
        let correction: UITextAutocorrectionType = isProse ? .default : .no

        guard autocorrectionType != correction else {
            return
        }

        for view in [self, standIn] {
            view.autocorrectionType = correction
            view.autocapitalizationType = isProse ? .sentences : .none
            view.smartQuotesType = isProse ? .default : .no
            view.smartDashesType = isProse ? .default : .no
            view.smartInsertDeleteType = isProse ? .default : .no
        }

        guard isFirstResponder else {
            return
        }

        // Not at once: this is called in the middle of SwiftUI's update, as a program that takes messages starts or
        // ends. The keyboard's row of words may come or go with it, and SwiftUI draws the screen again for that.
        Task {
            reloadKeyboard()
        }
    }

    // MARK: Under a sheet

    /// What the view is to have once nothing is presented over its screen.
    enum Owed {
        case keyboard, itsLook
    }

    var owesItself: Set<Owed> = []

    /// What looks whether the sheet is gone: UIKit tells the screen below nothing of it. It looks only while something
    /// is owed.
    private var settling: Task<Void, Never>?

    /// Takes the keyboard, or has it once nothing is presented over the screen.
    func takeKeyboard() {
        guard !isUnderAPresentedScreen else {
            owe(.keyboard)

            return
        }

        _ = becomeFirstResponder()
    }

    /// Has the keyboard look as the view says now, if it has it. Under a sheet the view is still the one that has it,
    /// for UIKit, which has only put it away: to load it anew brought it up over the sheet, and what was typed there
    /// went into this field.
    private func reloadKeyboard() {
        guard isFirstResponder else {
            return
        }

        guard !isUnderAPresentedScreen else {
            owe(.itsLook)

            return
        }

        reloadInputViews()
    }

    private func owe(_ owed: Owed) {
        owesItself.insert(owed)
        settle()
    }

    private func settle() {
        guard settling == nil else {
            return
        }

        settling = Task { [weak self] in
            while await self?.isStillOwed() == true {}

            self?.settling = nil
        }
    }

    /// One look, a moment later: whether the sheet is still there. Without it what is owed is paid.
    private func isStillOwed() async -> Bool {
        guard (try? await Task.sleep(for: .milliseconds(200))) != nil, window != nil, !owesItself.isEmpty else {
            return false
        }

        guard !isUnderAPresentedScreen else {
            return true
        }

        let owed = owesItself

        owesItself = []

        if owed.contains(.keyboard) {
            takeKeyboard()
        }

        if owed.contains(.itsLook) {
            reloadKeyboard()
        }

        return false
    }
}
