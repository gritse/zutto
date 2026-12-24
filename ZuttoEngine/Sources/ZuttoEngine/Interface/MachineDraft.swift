//
//  MachineDraft.swift
//  ZuttoEngine
//

public import Foundation

/// What a form edits. A plain value: keep it in `@State` and bind its fields.
public nonisolated struct MachineDraft: Hashable, Sendable {
    public var name = "", host = "", port = "22", user = "", system = MachineSystem.linux

    public init() {}

    /// To edit one.
    @MainActor public init(_ machine: Machine) {
        name = machine.name
        host = machine.host
        port = String(machine.port)
        user = machine.user
        system = machine.system
    }

    public enum Field: Hashable, Sendable { case name, host, port, user }

    public enum Problem: Hashable, Sendable {
        case missing, notAHost, notAPort, nameTaken

        /// Said of the host: another machine in the list is this one, at the same host and port for the same user.
        case alreadyListed

        /// A sentence for under the field; `nil` for `.missing`, which an empty field says itself.
        public var explanation: LocalizedStringResource? {
            switch self {
            case .missing: nil
            case .notAHost: .engine("This is no name or address of a machine.")
            case .notAPort: .engine("A port is a number from 1 to 65535.")
            case .nameTaken: .engine("Another machine has this name.")
            case .alreadyListed: .engine("This machine is in the list already, for this user.")
            }
        }
    }
}
