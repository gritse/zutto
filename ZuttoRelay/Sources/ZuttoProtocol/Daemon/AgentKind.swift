//
//  AgentKind.swift
//  Zutto
//

/// Which agent of a Linux machine `zutto-session daemon` and `connect` are, as the
/// environment says (`ZUTTO_AGENT_KIND`): the person's own when it says nothing, or
/// another of the same user's, with places of its own (`LinuxAgentPlaces`), which
/// share nothing with it. A Debug Zutto says `debug`, so that trying a build never
/// touches the catalog of the person's real one; a test says a name of its own.
///
/// It is a name and not a path: the client cannot know a path on the machine, and a
/// socket's path has to stay short.
public nonisolated struct AgentKind: Equatable, Sendable {
    /// The variable that names the kind.
    public static let variable = "ZUTTO_AGENT_KIND"

    /// The kind of a Debug Zutto's agent.
    public static let debug = AgentKind(checked: "debug")

    /// The person's own agent.
    public static let usual = AgentKind(checked: nil)

    /// How long a name may be.
    static let maxNameLength = 16

    /// The kind's name, or `nil` for the person's own agent.
    public let name: String?

    private init(checked name: String?) {
        self.name = name
    }

    /// The kind of this name: 1 to 16 of the letters `a` to `z` and the digits.
    ///
    /// - Returns: `nil` for a name that is none.
    public init?(name: String) {
        let bytes = name.utf8

        guard (1...Self.maxNameLength).contains(bytes.count), bytes.allSatisfy(Self.isAllowed) else {
            return nil
        }

        self.name = name
    }

    /// The kind an environment names: the person's own when the variable is not
    /// there or empty.
    ///
    /// - Returns: `nil` when the variable says something that is no name.
    public init?(environment: [String: String]) {
        guard let said = environment[Self.variable], !said.isEmpty else {
            self = .usual

            return
        }

        self.init(name: said)
    }

    /// What is said when the variable names no kind.
    public static let refusal = "\(variable) has to be 1 to \(maxNameLength) of the letters a to z and the digits"

    /// The ending a place of this kind has: nothing, or a dash and the name.
    package var suffix: String {
        name.map { "-" + $0 } ?? ""
    }

    private static func isAllowed(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte) || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
    }
}
