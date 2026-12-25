//
//  SessionAttachmentTries.swift
//  Zutto
//

/// How often a tab that could not attach tries again before it says that its session
/// is lost, which the app hands in: a try is as long as the app's way to the session
/// makes it, so each app says how many are worth the wait. With 2, the third attach
/// in a row that fails is the loss. One count is kept for both
/// (`SessionAttachment.tries`).
nonisolated struct SessionAttachmentTries: Equatable, Sendable {
    /// With a holder that does not listen yet, as the agent tells a session before
    /// its holder listens, or with a machine that is not reached while the tab
    /// attaches. Such a try fails at once.
    var notListening: Int

    /// With a session that is there and does not answer. Such a try takes all the
    /// time an answer may take.
    var withoutAnswer: Int

    init(notListening: Int, withoutAnswer: Int) {
        self.notListening = notListening
        self.withoutAnswer = withoutAnswer
    }

    /// The count that keeps a tab from trying again by itself, whatever it meets.
    var spent: Int {
        max(notListening, withoutAnswer)
    }
}
