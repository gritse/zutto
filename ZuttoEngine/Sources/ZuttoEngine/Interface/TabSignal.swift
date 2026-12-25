//
//  TabSignal.swift
//  ZuttoEngine
//

/// What a dot says about the program in a tab. The cases are in order of urgency, the least urgent first: a
/// workspace, a folder and a machine show the most urgent of what is in them.
///
/// Nothing marks a finished or failed tab as seen yet: it stays so until its program reports something else, also
/// after the person looked at it on a Mac. Showing a tab's terminal here will mark it, as the Mac's window does for
/// a tab in sight, and it is idle from then on.
public nonisolated enum TabSignal: Comparable, CaseIterable, Sendable {
    /// Its program waits for the person, and has nothing new to tell.
    case idle

    /// Its program finished what it was asked to do.
    case finished

    case working

    /// What its program was asked to do ended with an error.
    case failed

    /// Its program cannot go on until the person answers it.
    case needsYou

    /// Whether it is news for the person: the tab needs them, failed or finished.
    public var isNews: Bool {
        switch self {
        case .needsYou, .failed, .finished: true
        case .idle, .working: false
        }
    }
}
