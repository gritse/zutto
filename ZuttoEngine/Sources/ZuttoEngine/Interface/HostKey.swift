//
//  HostKey.swift
//  ZuttoEngine
//

/// A machine's host key, as a person compares it.
public nonisolated struct HostKey: Hashable, Sendable {
    /// "ED25519"
    public let kind: String

    /// "SHA256:…", as `ssh-keygen -l` prints it. Show it exactly: a `Text` breaks a word that is longer than its line
    /// with a hyphen, which no fingerprint has, and a zero-width space (U+200B) between the characters of what is drawn
    /// lets the line end anywhere without one.
    public let fingerprint: String

    public init(kind: String, fingerprint: String) {
        self.kind = kind
        self.fingerprint = fingerprint
    }
}
