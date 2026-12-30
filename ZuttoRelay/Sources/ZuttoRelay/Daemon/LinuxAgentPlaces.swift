//
//  LinuxAgentPlaces.swift
//  Zutto
//

/// Where the agent of a Linux machine keeps what it keeps, `zutto-session daemon` as
/// `connect` starts it: one place for each user, machine and kind of agent
/// (`AgentKind`), fixed, whatever the login's environment says
/// (`XDG_DATA_HOME` is not read), so that every login finds the same agent.
///
/// ```
/// ~/.local/share/zutto/catalog/<machine>/catalog.json   the catalog, and beside it
///                                       catalog.json.old, settings.json, colors.json,
///                                       programs.json, push.json, old-sessions-ended
/// /tmp/zutto-<uid>/agent/agent                          the catalog's socket
/// /tmp/zutto-<uid>/agent/daemon-<number>-<installed>    the daemon's own socket
/// /tmp/zutto-<uid>/agent/<UUID>                         a session's
/// /tmp/zutto-<uid>/agent/lock                           the catalog's lock
/// ```
///
/// Another kind has `zutto-<kind>` and `agent-<kind>` in their place.
///
/// The catalog is under the machine's id, so that a home folder two machines share
/// keeps a catalog for each. The lock is beside the sockets and not beside the
/// catalog: it only ever decides between agents of one user on one machine, which
/// `/tmp` is the machine's own to, and a home folder on a network may refuse a lock
/// or keep a dead machine's. The sockets' folder is inside the folder of the sessions
/// that are asked for by name (`SessionFolder`), which the old sessions of a Zutto
/// before the catalog are in.
///
/// A value: what the machine is, is handed in, and nothing here asks the system.
public nonisolated struct LinuxAgentPlaces: Equatable, Sendable {
    /// The user's home folder.
    public let home: String

    /// The user's id.
    public let uid: UInt32

    /// The machine's name for its catalog (`machine(id:hostName:)`).
    public let machine: String

    /// Which agent of the user's it is.
    public let kind: AgentKind

    public init(home: String, uid: UInt32, machine: String, kind: AgentKind) {
        self.home = home.count > 1 && home.hasSuffix("/") ? String(home.dropLast()) : home
        self.uid = uid
        self.machine = machine
        self.kind = kind
    }

    /// The folder of everything the agent keeps between its starts.
    public var dataFolder: String {
        (home == "/" ? "" : home) + "/.local/share/zutto" + kind.suffix
    }

    /// The folder of this machine's catalog.
    public var catalogFolder: String {
        dataFolder + "/catalog/" + machine
    }

    /// The catalog, with its lock beside the sockets.
    public var catalog: CatalogPlace {
        CatalogPlace(folder: catalogFolder, lock: lock)
    }

    /// The folder of the user's sessions that are asked for by name, which the
    /// sockets' folder is in, as the system has it on Linux (`Platform.sessionFolder`).
    public var userFolder: String {
        "/tmp/zutto-\(uid)"
    }

    /// The folder of the agent's sockets and its lock, the user's alone.
    public var socketFolder: String {
        userFolder + "/agent" + kind.suffix
    }

    /// The catalog's socket (`AgentSocket`).
    public var agentSocket: String {
        socketFolder + "/" + AgentSocket.name
    }

    /// The catalog's lock.
    public var lock: String {
        socketFolder + "/lock"
    }

    /// The socket of the daemon of a build, which its `hello` says.
    public func daemonSocket(of build: ProgramBuild) -> String {
        socketFolder + "/" + DaemonSocket.prefix + build.text
    }

    /// The mark that the sessions a Zutto before the catalog left were ended, once,
    /// beside the catalog (`OldSessions`).
    public var oldSessionsMark: String {
        catalogFolder + "/old-sessions-ended"
    }

    /// The machine's name for its catalog: its id, as the system keeps it
    /// (`/etc/machine-id`, or D-Bus's), or `host-` and its host's name where it has
    /// none. Only letters, digits, dots and dashes are kept of either.
    ///
    /// - Parameters:
    ///   - id: What the machine's id file says, or `nil` when there is none.
    ///   - hostName: The host's name, or `nil` when it cannot be read.
    public static func machine(id: String?, hostName: String?) -> String {
        if let id = id.map(kept), !id.isEmpty {
            return id
        }

        let name = hostName.map(kept) ?? ""

        return "host-" + (name.isEmpty ? "unknown" : name)
    }

    /// How many bytes of a name are kept: a machine's id has 32.
    static let maxMachineLength = 64

    /// What is kept of a name, so that it is one folder's name.
    private static func kept(_ text: String) -> String {
        let bytes = text.utf8.filter { byte in
            (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte)
                || (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte)
                || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
                || byte == UInt8(ascii: ".") || byte == UInt8(ascii: "-")
        }

        // A name of dots alone would be this folder or the one above it.
        guard bytes.contains(where: { $0 != UInt8(ascii: ".") }) else {
            return ""
        }

        return String(decoding: bytes.prefix(maxMachineLength), as: UTF8.self)
    }
}
