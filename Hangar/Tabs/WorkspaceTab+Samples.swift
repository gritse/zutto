//
//  WorkspaceTab+Samples.swift
//  Hangar
//

// Ready-made tabs for previews and tests, so that neither builds them by hand.
//
// Not inside `#if DEBUG`: previews are compiled in release builds too, and one that
// used a sample would not build there.

nonisolated extension WorkspaceTab {
    /// A tab that has Claude Code running in it, in the state that makes its dot show
    /// `signal`.
    static func sample(id: ID, title: String? = nil, showing signal: TabSignal) -> WorkspaceTab {
        switch signal {
        case .idle:
            WorkspaceTab(id: id, title: title, status: .claudeCode(.idle))

        case .finished:
            WorkspaceTab(id: id, title: title, status: .claudeCode(.done), attention: .finished)

        case .working:
            WorkspaceTab(id: id, title: title, status: .claudeCode(.working))

        case .failed:
            WorkspaceTab(id: id, title: title, status: .claudeCode(.failed), attention: .failed)

        case .needsInput:
            WorkspaceTab(id: id, title: title, status: .claudeCode(.blocked), attention: .needsInput)
        }
    }
}
