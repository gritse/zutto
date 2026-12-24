//
//  PinnedLibrary.swift
//  Zutto
//

/// What is known to be wrong in the SSH library at the version `Package.swift` pins,
/// apple/swift-nio-ssh 0.15.5, and what the tests therefore expect of it. A pin that
/// mends one sets it to `false` here, in the same change, and the tests then hold the
/// package to the mended behaviour.
enum PinnedLibrary {
    /// While a machine renews its keys, the library throws away what a channel sends:
    /// a write fails, and a window adjustment, a channel's opening and its end are
    /// lost without a word. A channel that lost its window adjustment gets no more
    /// output, for good.
    ///
    /// One loss this package cannot even report: a write that the library has to
    /// split, because it is longer than the machine takes in one packet (32 KB with
    /// OpenSSH) or than what is left of the channel's window, has its promise on the
    /// last piece alone, so an earlier piece thrown away then is missing in silence.
    /// What is typed is far shorter and is never split; a paste may be.
    static let losesWhatIsSentWhileKeysAreRenewed = true

    /// The library wants a MAC algorithm in common with the machine although its only
    /// ciphers, AES-GCM, use none: a machine that offers the `-etm` kinds alone is not
    /// reached.
    static let wantsAMACInCommon = true
}
