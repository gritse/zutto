//
//  AppTermination.swift
//  Hangar
//

import AppKit

/// Quits the app through `NSApplication`, and turns the window's one answer to "may the
/// app quit?" into what `NSApplication` wants to hear.
///
/// The app asks in `applicationShouldTerminate`, which wants its answer on return:
/// yes, no, or later. The window answers through `answer`, when it knows: at once when
/// nothing is running, and only after the person answered a question otherwise. So an
/// answer that comes while the app is still asking is what the app is told on return,
/// and one that comes afterwards is passed on as the reply the app was told to wait
/// for. Nothing here depends on which of the two it is.
final class AppTermination: AppTerminating {
    /// Where the app is with its question.
    private enum Phase {
        /// The app has not asked, or has its answer.
        case idle

        /// `applicationShouldTerminate` is asking right now. The answer is kept for its return.
        case asking(answer: Bool?)

        /// The app was told to wait for the answer.
        case waiting
    }

    private var phase = Phase.idle

    private let terminate: () -> Void
    private let reply: (Bool) -> Void

    /// - Parameters:
    ///   - terminate: Asks the app to quit. Tests replace it.
    ///   - reply: Gives the app the answer it was told to wait for. Tests replace it.
    init(
        terminate: @escaping () -> Void = { NSApp.terminate(nil) },
        reply: @escaping (Bool) -> Void = { NSApp.reply(toApplicationShouldTerminate: $0) }
    ) {
        self.terminate = terminate
        self.reply = reply
    }

    func quit() {
        terminate()
    }

    /// Asks whether the app may quit, for `applicationShouldTerminate`.
    ///
    /// - Parameter ask: Puts the question to the window. Its answer comes through
    ///   `answer`, before `ask` returns or any time after.
    /// - Returns: The answer when it came at once, and "later" otherwise.
    func shouldTerminate(asking ask: () -> Void) -> NSApplication.TerminateReply {
        phase = .asking(answer: nil)

        ask()

        guard case .asking(let answer?) = phase else {
            phase = .waiting

            return .terminateLater
        }

        phase = .idle

        return answer ? .terminateNow : .terminateCancel
    }

    func answer(_ shouldQuit: Bool) {
        switch phase {
        case .asking:
            phase = .asking(answer: shouldQuit)

        case .waiting:
            phase = .idle

            reply(shouldQuit)

        case .idle:
            // Nobody asked.
            break
        }
    }
}
