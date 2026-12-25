//
//  WhatIsKept.swift
//  ZuttoEngine
//

/// Lets the owner of the connections ask the store, which is made after it, what is
/// kept now: the host key for a place, and whether this phone's key is one it cannot
/// use.
final class WhatIsKept {
    var hostKey: (HostPlace) -> String? = { _ in nil }
    var isPhoneKeyUnusable: () -> Bool = { false }
}
