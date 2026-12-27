//
//  Workspace.swift
//  ZuttoEngine
//

public import Observation
internal import ZuttoClient

/// A workspace on a machine, with its tabs. One object for one id in the whole run; one that went keeps its last
/// values and changes no more.
@MainActor @Observable
public final class Workspace: Identifiable {
    public nonisolated let id: ID

    /// What to show, never empty, as on the Mac: the name the person gave it, else what its first tab is called,
    /// else "Workspace" and its number.
    public internal(set) var label: String

    /// What the person called it, for a rename field; `nil` while they gave it no name.
    public internal(set) var name: String?

    /// The SF Symbol the person gave it on a Mac, by its name: one of those the Mac's picker has. `nil` for none, and
    /// for a name that is not among them, as a later Zutto's, for which the Mac shows its default icon too.
    public internal(set) var icon: String?

    /// The SF Symbols a workspace can have, by their names, in the order the Mac's picker shows them: the same in every
    /// Zutto, so that each shows what another chose.
    public nonisolated static let icons = WorkspaceIconChoice.all.map(\.symbol)

    /// The colour the person gave its icon; `nil` for none, and for one this app does not know.
    public internal(set) var color: WorkspaceColor?

    /// Its tabs, in the Mac's order, the panes of a split tab one by one. It changes when a tab comes, goes or moves,
    /// never for a dot or a title.
    public internal(set) var tabs: [WorkspaceTab]

    /// The most urgent signal of its tabs; `nil` when no program in them reports.
    public internal(set) var signal: TabSignal?

    public internal(set) var counts: TabCounts

    /// Whether Claude Code runs in one of its tabs: for the Claude mark, while `icon` is `nil`.
    public internal(set) var runsClaudeCode: Bool

    /// Whether a change can be asked of its machine now (`Machine.takesChanges`): here too, as a row does not have
    /// its machine at hand.
    public internal(set) var takesChanges: Bool

    init(id: ID, showing shown: WorkspaceShown) {
        self.id = id
        label = shown.label
        name = shown.name
        icon = shown.icon
        color = shown.color
        tabs = []
        signal = shown.signal
        counts = shown.counts
        runsClaudeCode = shown.runsClaudeCode
        takesChanges = shown.takesChanges
    }

    /// It names its machine too. A text, so that it fits a navigation path and `@SceneStorage`.
    public nonisolated struct ID: RawRepresentable, Hashable, Codable, Sendable {
        let id: ListID

        // By the two parts: what a type with a raw value gets by itself compares, and hashes, the text, made each
        // time. As JSON it stays that text.
        public static func == (one: ID, other: ID) -> Bool {
            one.id == other.id
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(id)
        }

        public var machine: Machine.ID {
            id.machine
        }

        public var rawValue: String {
            id.rawValue
        }

        public init?(rawValue: String) {
            guard let id = ListID(rawValue: rawValue) else {
                return nil
            }

            self.id = id
        }

        init(machine: Machine.ID, workspace: String) {
            id = ListID(machine: machine, inCatalog: workspace)
        }
    }
}
