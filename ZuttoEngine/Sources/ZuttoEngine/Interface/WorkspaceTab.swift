//
//  WorkspaceTab.swift
//  ZuttoEngine
//

public import Foundation
public import Observation

/// A tab of a workspace: a session on its machine. One object for one id in the whole run; one that went keeps its
/// last values and changes no more.
@MainActor @Observable
public final class WorkspaceTab: Identifiable {
    public nonisolated let id: ID

    /// The workspace it is in. It changes when the tab is moved; the tab's own id does not.
    public internal(set) var workspace: Workspace.ID

    /// What to show, never empty, as on the Mac: its name, else its terminal's title, else the folder its shell is
    /// in, as the machine says it, and the machine's name until it said one.
    public internal(set) var label: String

    /// What the person called it, for a rename field; `nil` while they gave it no name.
    public internal(set) var name: String?

    /// The folder its shell is in, as the machine says it, whole; `nil` until it said one.
    public internal(set) var directory: String?

    /// What its dot says; `nil` while no program in it reports, as in a plain shell.
    public internal(set) var signal: TabSignal?

    /// Since when its program is in the state that `signal` says: for "needs you for 5 minutes", and to sort by. It
    /// is of the record that gives the signal: the program's own, and for a tab that needs the person the earliest
    /// moment its machine said of what waits, the program or a task it started. `nil` while no program reports,
    /// where the machine said no time, and for a machine whose Zutto is older than 0.1.9 until its program's state
    /// changes.
    ///
    /// The machine's clock says it, and nothing here holds it against this phone's: what the objects say is made
    /// from what the machines told alone, so that a row is written only when something changed there. A machine
    /// whose clock is ahead says a moment that is still to come, so a screen that subtracts takes less than
    /// nothing for nothing.
    public internal(set) var signalSince: Date?

    /// Whether Claude Code runs in it, as the program says of itself.
    public internal(set) var runsClaudeCode: Bool

    public internal(set) var phase: Phase

    /// What closing it would end, as its machine saw it up to a second ago.
    public internal(set) var running: Running

    /// Whether a change can be asked of its machine now (`Machine.takesChanges`): here too, as a row does not have
    /// its machine at hand.
    public internal(set) var takesChanges: Bool

    init(id: ID, showing shown: TabShown) {
        self.id = id
        workspace = shown.workspace
        label = shown.label
        name = shown.name
        directory = shown.directory
        signal = shown.signal
        signalSince = shown.signalSince
        runsClaudeCode = shown.runsClaudeCode
        phase = shown.phase
        running = shown.running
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

        init(machine: Machine.ID, session: String) {
            id = ListID(machine: machine, inCatalog: session)
        }
    }

    /// Whether its session runs.
    public nonisolated enum Phase: Hashable, Sendable {
        /// Its session is being started.
        case starting

        case running

        /// Its session ended, and why. The tab stays, with its place, until it is closed or started again.
        case ended(Ending)
    }

    /// Why a tab's session ended. It grows: keep a `default`.
    public nonisolated enum Ending: Hashable, Sendable {
        /// Its shell ended as soon as it started.
        case shellEnded

        /// Its machine restarted, or its process was ended.
        case lost

        /// It was ended because somebody asked.
        case asked

        /// It was ended to be started again under the newest Zutto there.
        case renewing

        case unknown

        /// A sentence for it, in the app's language.
        public var explanation: LocalizedStringResource {
            switch self {
            case .shellEnded: .engine("This tab's shell ended as soon as it started.")
            case .lost: .engine("This tab's session was lost: its machine restarted, or its process was ended.")
            case .asked: .engine("This tab's session was ended.")
            case .renewing: .engine("This tab's session was ended to be started again under the newest Zutto there.")
            case .unknown: .engine("This tab's session ended.")
            }
        }
    }

    /// What runs in a tab. It grows: keep a `default`.
    public nonisolated enum Running: Hashable, Sendable {
        /// Its session ended: nothing runs.
        case nothing

        /// Its shell waits at its prompt.
        case prompt

        /// A program has the terminal, by the name of its file.
        case program(String)

        /// The machine did not say, or could not tell.
        case unknown
    }
}
