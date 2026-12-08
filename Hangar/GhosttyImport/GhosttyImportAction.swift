//
//  GhosttyImportAction.swift
//  Hangar
//

/// Everything that can happen to the offer to copy the person's Ghostty settings.
nonisolated enum GhosttyImportAction: Equatable, Sendable {
    /// The answer to "is there anything to offer?": Hangar has no config of its own,
    /// Ghostty has settings, and the question was not asked before.
    case checked(isAvailable: Bool)

    /// The person chose "Copy Settings".
    case accepted

    /// The person chose "Not Now", or dismissed the question.
    case declined

    /// The settings were copied. They are read at once, and the summary is shown.
    case copied(GhosttyImportSummary)

    /// The person has read what was copied.
    case summaryDismissed

    /// Copying failed.
    case failed(message: String)

    /// The person has read why copying failed.
    case failureDismissed
}
