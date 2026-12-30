//
//  PushAgentWord+Mark.swift
//  ZuttoEngine
//

internal import CryptoKit
internal import Foundation
internal import ZuttoPush

nonisolated extension PushAgent.Word {
    /// What tells this word from another in `push.json`, which has no address in it.
    var mark: String {
        switch self {
        case .tell(let phone, let address, let states):
            Data(SHA256.hash(data: Data(([phone.uuidString, address.text] + states.sorted()).joined(separator: "\n").utf8))).base64URL

        case .tellNoMore(let phone):
            phone.uuidString
        }
    }

    /// Whether it has the agent tell this phone something.
    var isTelling: Bool {
        if case .tell = self {
            return true
        }

        return false
    }

    var phone: UUID {
        switch self {
        case .tell(let phone, _, _), .tellNoMore(let phone): phone
        }
    }
}
