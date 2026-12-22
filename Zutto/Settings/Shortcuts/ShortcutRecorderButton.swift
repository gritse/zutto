//
//  ShortcutRecorderButton.swift
//  Zutto
//

import AppKit

/// Shows the keys of a command. Clicked, or pressed with Space, it takes the next key
/// press for the new ones, before the menu sees it.
final class ShortcutRecorderButton: NSButton {
    var stroke: KeyStroke? {
        didSet {
            showTitle()
        }
    }

    /// Told the keys that were pressed, or `nil` to take them away.
    var record: (KeyStroke?) -> Void = { _ in }

    /// Whether the next key press is taken. It ends when another view or another window
    /// gets the keyboard.
    private(set) var isRecording = false {
        didSet {
            showTitle()
        }
    }

    init() {
        super.init(frame: .zero)

        bezelStyle = .push
        target = self
        action = #selector(startRecording)
        showTitle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override var acceptsFirstResponder: Bool { true }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)

        let center = NotificationCenter.default

        center.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        isRecording = false

        if let newWindow {
            center.addObserver(self, selector: #selector(stopRecording), name: NSWindow.didResignKeyNotification, object: newWindow)
        }
    }

    override func resignFirstResponder() -> Bool {
        isRecording = false

        return super.resignFirstResponder()
    }

    // The window offers a press with Command or Control to its views before the menu.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording, event.type == .keyDown else {
            return super.performKeyEquivalent(with: event)
        }

        take(event)

        return true
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else {
            super.keyDown(with: event)

            return
        }

        take(event)
    }

    @objc private func startRecording() {
        isRecording = window?.makeFirstResponder(self) == true
    }

    @objc private func stopRecording() {
        isRecording = false
    }

    private func take(_ event: NSEvent) {
        KeyRepeats.swallow()

        switch RecordedKey(event) {
        case .stroke(let stroke):
            isRecording = false
            record(stroke)

        case .clear:
            isRecording = false
            record(nil)

        case .cancel:
            isRecording = false

        case .moveOn:
            isRecording = false

            if event.modifierFlags.contains(.shift) {
                window?.selectPreviousKeyView(self)
            } else {
                window?.selectNextKeyView(self)
            }

        case .refused:
            NSSound.beep()
        }
    }

    private func showTitle() {
        title = isRecording ? String(localized: "Press the keys…") : stroke?.symbols ?? String(localized: "None")
        contentTintColor = isRecording ? .controlAccentColor : nil
        setAccessibilityValue(title)
    }
}
