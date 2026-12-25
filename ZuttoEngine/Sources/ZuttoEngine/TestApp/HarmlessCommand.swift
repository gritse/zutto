//
//  HarmlessCommand.swift
//  ZuttoEngine
//

/// What came of the harmless command the engine's test app has run on a machine
/// (`ZuttoStore.harmlessCommand`). Nothing in it is the machine's text.
nonisolated enum HarmlessCommand: Hashable, Sendable {
    /// The connection was not there, and why, as the word whoever asks is told.
    case notOpen(String)

    /// The connection was there and no program was run on it, and why.
    case notRun(String)

    /// It ran: whether the line it was sent came back, and how it ended.
    case ran(echoed: Bool, ending: String)

    /// What came of it in a sentence, in English, as the test app is.
    var words: String {
        switch self {
        case .notOpen(let why):
            "No connection: \(why)"

        case .notRun(let why):
            "Not run: \(why)"

        case .ran(let echoed, let ending):
            "cat \(echoed ? "sent the line back" : "did not send the line back") and ended: \(ending)"
        }
    }
}
