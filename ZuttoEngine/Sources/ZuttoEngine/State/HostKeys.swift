//
//  HostKeys.swift
//  ZuttoEngine
//

/// Lets the handler of the logins ask the store, which is made after it, for the host
/// key that is kept for a place now.
final class HostKeys {
    var kept: (HostPlace) -> String? = { _ in nil }
}
