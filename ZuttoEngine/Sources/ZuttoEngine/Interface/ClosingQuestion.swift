//
//  ClosingQuestion.swift
//  ZuttoEngine
//

/// What closing a tab or a workspace would end, as the person is asked: `closingQuestion(for:)` makes it, and
/// `close(_:)` closes exactly what it lists, whatever changed since.
public nonisolated struct ClosingQuestion: Hashable, Sendable, Identifiable {
    /// The tabs that are closed, in the list's order. None for a workspace without tabs.
    public let tabs: [Entry]

    /// The workspace that goes too once it is empty: the one that was asked about, or the one a tab was the last
    /// of. `nil` for a tab that leaves others behind.
    public let workspace: WorkspaceEntry?

    /// Whether anything runs in a tab, as far as its machine said: `false` when every tab has ended, and for a
    /// workspace without tabs, which close without a question.
    public var needsAsking: Bool {
        tabs.contains { $0.running != .nothing }
    }

    /// What it lists: a question about the same things is the same question.
    public var id: ClosingQuestion {
        self
    }

    public init(tabs: [Entry], workspace: WorkspaceEntry?) {
        self.tabs = tabs
        self.workspace = workspace
    }

    /// A tab that is closed, as the list called it when the question was made.
    public struct Entry: Hashable, Sendable, Identifiable {
        public let id: WorkspaceTab.ID
        public let label: String

        /// What closing it ends.
        public let running: WorkspaceTab.Running

        public init(id: WorkspaceTab.ID, label: String, running: WorkspaceTab.Running) {
            self.id = id
            self.label = label
            self.running = running
        }
    }

    /// The workspace that goes with its tabs, as the list called it when the question was made.
    public struct WorkspaceEntry: Hashable, Sendable, Identifiable {
        public let id: Workspace.ID
        public let label: String

        public init(id: Workspace.ID, label: String) {
            self.id = id
            self.label = label
        }
    }
}
