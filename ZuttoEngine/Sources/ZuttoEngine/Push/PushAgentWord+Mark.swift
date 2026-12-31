//
//  PushAgentWord+Mark.swift
//  ZuttoEngine
//

internal import CryptoKit
internal import Foundation
internal import ZuttoProtocol
internal import ZuttoPush

nonisolated extension PushAgent.Word {
    /// What tells this word from another in `push.json`, which has no address in it. The rules
    /// are left out: a machine that goes by older ones tells this phone all the same, and is not
    /// said to do so only from its next connection on.
    var mark: String {
        switch self {
        case .tell(let phone, let address, let states, _):
            Data(SHA256.hash(data: Data(([phone.uuidString, address.text] + states.sorted()).joined(separator: "\n").utf8))).base64URL

        case .tellNoMore(let phone):
            phone.uuidString
        }
    }

    /// What tells the rules in it from others, which nobody decides by but the page about them.
    var rulesMark: String? {
        guard case .tell(_, _, _, let rules) = self else {
            return nil
        }

        return Data(SHA256.hash(data: Data(DaemonLine.encoded(rules))).prefix(12)).base64URL
    }

    /// Whether it has the agent tell this phone something.
    var isTelling: Bool {
        if case .tell = self {
            return true
        }

        return false
    }

    /// Whether it has the agent tell the same of the same phone, by whatever rules.
    func tellsTheSame(as other: PushAgent.Word) -> Bool {
        guard case .tell(let phone, let address, let states, _) = self,
              case .tell(let otherPhone, let otherAddress, let otherStates, _) = other else {
            return self == other
        }

        return phone == otherPhone && address == otherAddress && states == otherStates
    }

    var phone: UUID {
        switch self {
        case .tell(let phone, _, _, _), .tellNoMore(let phone): phone
        }
    }
}
