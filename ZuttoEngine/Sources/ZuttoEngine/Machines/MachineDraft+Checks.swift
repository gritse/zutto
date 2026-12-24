//
//  MachineDraft+Checks.swift
//  ZuttoEngine
//

internal import Foundation

nonisolated extension MachineDraft {
    /// What will not do, by field, among the machines there are; empty when it can be
    /// saved. A name counts as taken whatever its capitals are, and so does a host.
    func problems(among records: [MachineRecord], editing id: Machine.ID? = nil) -> [Field: Problem] {
        var problems: [Field: Problem] = [:]
        let name = Self.trimmed(name)
        let host = Self.trimmed(host)
        let port = Self.trimmed(port)

        if name.isEmpty {
            problems[.name] = .missing
        } else if records.contains(where: { $0.id != id && $0.name.compare(name, options: .caseInsensitive) == .orderedSame }) {
            problems[.name] = .nameTaken
        }

        if host.isEmpty {
            problems[.host] = .missing
        } else if !Self.isAHost(host) {
            problems[.host] = .notAHost
        }

        if port.isEmpty {
            problems[.port] = .missing
        } else if Self.port(port) == nil {
            problems[.port] = .notAPort
        }

        if Self.trimmed(user).isEmpty {
            problems[.user] = .missing
        }

        // One machine is listed once: twice, its tabs would be shown twice. The same
        // machine for another user is another entry, and shares the host key.
        if problems[.host] == nil, problems[.port] == nil, problems[.user] == nil,
           let record = record(id: id ?? Machine.ID(rawValue: "")),
           records.contains(where: { $0.id != id && $0.isReachedAs(record) }) {
            problems[.host] = .alreadyListed
        }

        return problems
    }

    /// The machine it describes, without the blanks around what was typed; `nil` when
    /// its port is none.
    func record(id: Machine.ID) -> MachineRecord? {
        guard let port = Self.port(Self.trimmed(port)) else {
            return nil
        }

        return MachineRecord(
            id: id,
            name: Self.trimmed(name),
            host: Self.trimmed(host),
            port: port,
            user: Self.trimmed(user),
            system: system
        )
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A port, written in digits alone.
    private static func port(_ text: String) -> Int? {
        guard text.count <= 5, text.allSatisfy({ $0.isASCII && $0.isNumber }), let port = Int(text), (1...65535).contains(port) else {
            return nil
        }

        return port
    }

    /// Whether a text can be a machine's name or address: an IPv6 address, with a zone
    /// or without, a name of labels between dots, or an IPv4 address, which reads as
    /// one. It says nothing of whether there is such a machine.
    private static func isAHost(_ text: String) -> Bool {
        guard text.utf8.count <= 253 else {
            return false
        }

        // Only an IPv6 address has a colon: a port is the next field's.
        if text.contains(":") {
            let parts = text.split(separator: "%", maxSplits: 1, omittingEmptySubsequences: false)
            let hasAZone = parts.count < 2 || (!parts[1].isEmpty && parts[1].allSatisfy(isOfAZone))

            return HostPlace.address(text) != nil && hasAZone
        }

        let name = text.hasSuffix(".") ? text.dropLast() : text[...]

        return name.split(separator: ".", omittingEmptySubsequences: false).allSatisfy(isALabel)
    }

    /// A label of a name: 1 to 63 bytes of letters, digits, hyphens and underscores,
    /// with no hyphen at either end. Letters of other scripts count, as a name may
    /// have them, but not a letter that is only another form of one, as a full-width
    /// one: no machine is named so.
    private static func isALabel(_ label: Substring) -> Bool {
        !label.isEmpty
            && label.utf8.count <= 63
            && label.first != "-"
            && label.last != "-"
            && label.allSatisfy { $0.isASCII ? isOfAZone($0) && $0 != "." : $0.isLetter }
            && String(label) == label.precomposedStringWithCompatibilityMapping
    }

    /// A character of an interface's name, as a zone has it: an ASCII letter or
    /// digit, a hyphen, an underscore or a dot.
    private static func isOfAZone(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber || character == "-" || character == "_" || character == ".")
    }
}
