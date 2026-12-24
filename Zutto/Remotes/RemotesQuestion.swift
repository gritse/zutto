//
//  RemotesQuestion.swift
//  Zutto
//

import Foundation

/// The question before a change of the list of machines that takes something away: the
/// machine's entry, or the sessions of one that ends them with the last login there, which
/// Zutto's connection may be.
nonisolated struct RemotesQuestion: Equatable, Sendable {
    /// The change that is made once the person says yes.
    let edit: RemotesEdit

    /// The machine it is about, as the list had it.
    let machine: RemoteMachine

    /// Whether the machine's agent said last that its sessions end at logout, or `nil` when
    /// it said nothing yet.
    let endsAtLogout: Bool?

    /// Whether it was asked in the settings window, and not in Zutto's own.
    let isInSettings: Bool

    private var name: String { machine.name }

    /// A change of more than the checkbox is not only a Disable.
    var title: String {
        switch edit {
        case .remove: String(localized: "Remove “\(name)” from the list?")
        case .change(_, MachineChange(isEnabled: false)): String(localized: "Disable “\(name)”?")
        case .add, .change, .move: String(localized: "Change “\(name)”?")
        }
    }

    /// What the button that says yes reads.
    var confirmTitle: String {
        switch edit {
        case .remove: String(localized: "Remove")
        case .change(_, MachineChange(isEnabled: false)): String(localized: "Disable")
        case .add, .change, .move: String(localized: "Save")
        }
    }

    var message: String {
        var sentences: [String] = []

        if case .remove = edit {
            sentences.append(String(localized: "Its entry is taken out of remotes.json, with everything written in it."))
        }

        if endsAtLogout == true {
            sentences.append(String(localized: "Its sessions will end if Zutto’s connection is your last login there: \(name) ends them at logout. Zutto’s README says how to keep them, in “Keeping sessions after logout, and starting at boot”."))
        } else {
            if endsAtLogout == false {
                sentences.append(String(localized: "Its sessions keep running."))
            }

            if machine.isEnabled {
                sentences.append(String(localized: "To only hide it, disable it instead."))
            }
        }

        return sentences.joined(separator: " ")
    }
}

nonisolated extension RemotesEdit {
    /// Whether it ends Zutto's connection to the machine it is about, for good or to make
    /// another one.
    var endsConnection: Bool {
        switch self {
        case .add, .move: false
        case .remove: true
        case .change(_, let change): change.isEnabled == false || change.name != nil || change.destination != nil || change.kind != nil
        }
    }
}
