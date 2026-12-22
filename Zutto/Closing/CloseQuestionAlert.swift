//
//  CloseQuestionAlert.swift
//  Zutto
//

import AppKit

/// Asks the close question with an `NSAlert`: a sheet on the window while the window is
/// on screen, and an alert of its own while the window is minimised or gone.
///
/// Return answers with the default button, which closes. An `NSAlert`, and not a SwiftUI
/// alert: it can show without the window, and ⌘W cannot dismiss it behind the app's back.
final class CloseQuestionAlert: CloseQuestionAsking {
    var onAnswer: (CloseAnswer) -> Void = { _ in }

    /// The window the question belongs to, if the app has one right now.
    private let window: () -> NSWindow?

    /// The alert that is waiting for an answer.
    private var open: NSAlert?

    /// The key that answers no. An alert gives it to a button by itself only when the
    /// button reads "Cancel", which a translation would not.
    private static let escape = "\u{1B}"

    init(window: @escaping () -> NSWindow?) {
        self.window = window
    }

    func ask(_ confirmation: CloseConfirmation) {
        withdraw()

        let alert = NSAlert()

        alert.messageText = confirmation.title
        alert.informativeText = confirmation.message
        alert.addButton(withTitle: confirmation.confirmTitle)
        alert.addButton(withTitle: String(localized: "Cancel")).keyEquivalent = Self.escape

        if let choice = confirmation.leftoversChoice {
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = choice
        }

        open = alert

        if let window = window(), window.isVisible, !window.isMiniaturized {
            // The settings window may be in front of it, and the question behind that.
            window.makeKeyAndOrderFront(nil)

            // On the sheet the window already shows, if it shows one: a sheet for the
            // window itself would wait unseen behind that one.
            alert.beginSheetModal(for: window.attachedSheet ?? window) { [weak self] response in
                self?.answered(alert, with: response)
            }

            return
        }

        // An alert of its own blocks until it is answered. It starts from the run loop,
        // after the action that asked is over, so that the answer is not sent in the
        // middle of it. It must not start from a task: that would run it inside a job of
        // the main queue, and nothing else on that queue would run while the alert is up.
        RunLoop.main.perform(inModes: [.common]) { [weak self] in
            MainActor.assumeIsolated {
                self?.runAlone(alert)
            }
        }
    }

    private func runAlone(_ alert: NSAlert) {
        guard open === alert else {
            return
        }

        answered(alert, with: alert.runModal())
    }

    func withdraw() {
        guard let alert = open else {
            return
        }

        // Forgotten first, so that its closing is not taken for an answer.
        open = nil

        if let parent = alert.window.sheetParent {
            parent.endSheet(alert.window)
        } else if NSApp.modalWindow === alert.window {
            NSApp.abortModal()
        }
    }

    private func answered(_ alert: NSAlert, with response: NSApplication.ModalResponse) {
        guard open === alert else {
            return
        }

        open = nil

        guard response == .alertFirstButtonReturn else {
            onAnswer(.keep)

            return
        }

        onAnswer(alert.suppressionButton?.state == .on && alert.showsSuppressionButton ? .closeWithLeftovers : .close)
    }
}
