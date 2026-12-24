//
//  MachineRemark.swift
//  Zutto
//

import Foundation

/// What is wrong with a machine, in the two or three words its row in the settings has room
/// for. The whole of it is `ListedMachine.linkedWarning`.
nonisolated enum MachineRemark: Equatable, Sendable {
    /// Its agent is not reached, also while Zutto tries again by itself.
    case couldNotConnect

    /// Zutto there, or this one, is too old for the other.
    case updateNeeded

    /// It is connected to, and its sessions end with the last login there.
    case sessionsEndAtLogout

    init(_ trouble: CatalogTrouble) {
        switch trouble {
        case .olderVersion, .otherVersion, .tooOld: self = .updateNeeded
        default: self = .couldNotConnect
        }
    }

    /// What the row says.
    var text: String {
        switch self {
        case .couldNotConnect: String(localized: "Couldn’t connect")
        case .updateNeeded: String(localized: "Update needed")
        case .sessionsEndAtLogout: String(localized: "Sessions end at logout")
        }
    }

    /// Whether logging in to the machine may help, which it does not where Zutto is too old.
    var offersLogIn: Bool {
        self == .couldNotConnect
    }

    /// What stands over the whole of it.
    func title(of name: String) -> String {
        switch self {
        case .couldNotConnect: String(localized: "Couldn’t connect to “\(name)”")
        case .updateNeeded: String(localized: "Update needed for “\(name)”")
        case .sessionsEndAtLogout: String(localized: "Sessions on “\(name)” end at logout")
        }
    }
}
