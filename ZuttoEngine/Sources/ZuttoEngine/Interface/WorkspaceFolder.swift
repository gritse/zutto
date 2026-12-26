//
//  WorkspaceFolder.swift
//  ZuttoEngine
//

public import Observation

/// A folder of workspaces, and of other folders, as the person made it on a Mac. One object for one id in the whole
/// run; one that went keeps its last values and changes no more.
@MainActor @Observable
public final class WorkspaceFolder: Identifiable {
    public nonisolated let id: ID

    public internal(set) var name: String

    /// What is in it, in the Mac's order. Folders can be in folders. It changes when something comes, goes or moves,
    /// never for a dot or a title.
    public internal(set) var items: [ListItem]

    /// The most urgent signal in it, at any depth, for a closed folder; `nil` when no program in it reports.
    public internal(set) var signal: TabSignal?

    /// The tabs in it, at any depth.
    public internal(set) var counts: TabCounts

    /// Whether a change can be asked of its machine now (`Machine.takesChanges`): here too, as a row does not have
    /// its machine at hand.
    public internal(set) var takesChanges: Bool

    init(id: ID, showing shown: FolderShown) {
        self.id = id
        name = shown.name
        items = []
        signal = shown.signal
        counts = shown.counts
        takesChanges = shown.takesChanges
    }

    /// It names its machine too. A text and `Codable`: one id fits `@SceneStorage` as it is; several, as the folders
    /// a screen keeps open, fit it once they are coded as one value, as `@SceneStorage` takes no set.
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

        init(machine: Machine.ID, folder: String) {
            id = ListID(machine: machine, inCatalog: folder)
        }
    }
}
