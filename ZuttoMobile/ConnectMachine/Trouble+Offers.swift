//
//  Trouble+Offers.swift
//  Zutto
//

import ZuttoEngine

extension Trouble {
    /// Whether trying again can help: not while a host key waits for the person's word,
    /// and not where this app is too old. Another host key may have been another machine's,
    /// at the same address of another network.
    var offersTryAgain: Bool {
        if kind == .hostKeyChanged {
            return true
        }

        return switch remedy {
        case .tryAgain, .openSettings, .editMachine, .showPhoneKey, .updateThere: true
        default: false
        }
    }

    /// Whether what was typed in the form may be what is wrong.
    var offersEditing: Bool {
        switch kind {
        case .unknownName, .noAnswer, .nothingListens, .noSSHInCommon, .loginRefused: true
        default: false
        }
    }
}
