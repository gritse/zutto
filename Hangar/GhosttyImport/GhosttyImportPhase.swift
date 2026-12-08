//
//  GhosttyImportPhase.swift
//  Hangar
//

/// Where the window is with the offer to copy the person's Ghostty settings, which is
/// made once, on the first launch that finds Ghostty settings and none of Hangar's own.
nonisolated enum GhosttyImportPhase: Equatable, Sendable {
    /// Nothing is asked.
    case idle

    /// The person is being asked: "Use your Ghostty settings?"
    case offered

    /// The settings were copied. The summary says what was, and what was left out.
    case copied(GhosttyImportSummary)

    /// Copying failed. The message says why.
    case failed(message: String)
}
