//
//  NotifyingMachine+Text.swift
//  Zutto
//

import Foundation
import ZuttoEngine

extension NotifyingMachine {
    /// Where it stands: what became of the message the person asked for, while there is one.
    var text: LocalizedStringResource {
        switch test {
        case .sending: "Sending…"
        case .sent: "Sent. Waiting for it…"
        case .arrived: "It arrived."
        case .late: "Sent, but it did not arrive."
        case .notSent: standing == nil ? "The last message was not sent." : state.text
        case nil: state.text
        }
    }

    /// The machine's own words under it.
    var said: String? {
        if case .notSent(let said) = test {
            return said
        }

        if case .notOn(let said) = state, test == nil {
            return said
        }

        return nil
    }

    /// Whether it tells this phone, so that a message can be asked for, if not at this moment.
    var hasTest: Bool {
        switch state {
        case .on, .serverNotReached, .noCertificates, .lastNotSent: true
        case .turningOn, .atNextConnection, .tooOld, .notOn, .sameAs: false
        }
    }

    /// What is known to keep its messages from being sent, which says more than that one was not.
    private var standing: State? {
        switch state {
        case .serverNotReached, .noCertificates: state
        default: nil
        }
    }
}

extension NotifyingMachine.State {
    var text: LocalizedStringResource {
        switch self {
        case .on: "On"
        case .turningOn: "Turning On…"
        case .atNextConnection: "Turns on at the next connection"
        case .tooOld: "Update Zutto there"
        case .serverNotReached: "It cannot reach Zutto’s push server"
        case .noCertificates: "It has no certificates for a secure connection"
        case .lastNotSent: "The last message was not sent."
        case .notOn: "Not turned on"
        case .sameAs(let name): "Same machine as “\(name)”"
        }
    }
}
