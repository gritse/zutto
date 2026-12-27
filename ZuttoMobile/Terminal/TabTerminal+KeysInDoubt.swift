//
//  TabTerminal+KeysInDoubt.swift
//  Zutto
//

import ZuttoEngine

extension TabTerminal {
    /// Whether it is time to say that the last keys may be missing: once the terminal can be
    /// used again, as what covers it says enough until then. A message in doubt comes back
    /// into its field instead.
    var saysKeysAreInDoubt: Bool {
        doubtfulInput == .keys && takesInput
    }
}
