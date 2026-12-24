//
//  HostKeyQuestion.swift
//  ZuttoEngine
//

/// The key a machine shows and nobody trusted yet.
public nonisolated struct HostKeyQuestion: Hashable, Sendable, Identifiable {
    public let machine: Machine.ID
    public let shown: HostKey

    /// Prints the fingerprint on the machine, to compare.
    public let command: String

    public var id: Self {
        self
    }

    public init(machine: Machine.ID, shown: HostKey, command: String) {
        self.machine = machine
        self.shown = shown
        self.command = command
    }
}
