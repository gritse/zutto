//
//  ClosingQuestion.swift
//  ZuttoEngine
//

/// What closing a tab or a workspace would end, as the person is asked: `closingQuestion(for:)` makes it, and
/// `close(_:)` closes what it lists and nothing that came since.
public nonisolated struct ClosingQuestion: Hashable, Sendable, Identifiable {
    /// The tabs that are closed, in the list's order. None for a workspace without tabs.
    public internal(set) var tabs: [Entry]

    /// The workspace that goes too once it is empty: the one that was asked about, or the one a tab was the last
    /// of. `nil` for a tab that leaves others behind.
    public let workspace: WorkspaceEntry?

    /// Whether closing may end somebody's work: a program runs in a tab, or the machine did not say what does, or a
    /// message was written there and not sent. A shell that waits at its prompt closes without a question, as on the
    /// Mac, and so do a tab that has ended and a workspace without tabs.
    public var needsAsking: Bool {
        endsPrograms || hasUnsentMessage
    }

    /// Whether a message that was not sent goes with a tab.
    public var hasUnsentMessage: Bool {
        tabs.contains(where: \.hasUnsentMessage)
    }

    /// Whether a program runs in a tab, or may.
    public var endsPrograms: Bool {
        tabs.contains { tab in
            switch tab.running {
            case .program, .unknown: true
            case .nothing, .prompt: false
            }
        }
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

        /// Whether there is a message in its field that was not sent.
        public internal(set) var hasUnsentMessage: Bool

        public init(id: WorkspaceTab.ID, label: String, running: WorkspaceTab.Running, hasUnsentMessage: Bool = false) {
            self.id = id
            self.label = label
            self.running = running
            self.hasUnsentMessage = hasUnsentMessage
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
