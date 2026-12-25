//
//  MachinesEffect.swift
//  ZuttoEngine
//

/// Side effects of keeping the machines and this phone's key. What is about a file is
/// done at once, and its answer is taken before the store's function returns; what is
/// about the keychain is answered later.
nonisolated enum MachinesEffect: Equatable, Sendable {
    /// Read both files. The answer comes back as `filesRead`.
    case readFiles

    /// Write a file whole, in place of the one there. The answer comes back as `wrote`.
    case write(KeptContents)

    /// Set these files aside, without deleting them, and read both again.
    case setAside([KeptFile])

    /// Ask the keychain for this phone's key. The answer comes back as `keyRead`.
    case readKey

    /// Make a key, and keep it in place of any that is there. The answer comes back as
    /// `keyMade`.
    case makeKey

    /// Ask the keychain for the installation's id. The answer comes back as
    /// `installationRead`.
    case readInstallation

    /// Make an id for this installation and keep it. The answer comes back as
    /// `installationMade`.
    case makeInstallation

    /// Make an id for this run alone, which is kept nowhere. The answer comes back as
    /// `runNamed`.
    case nameThisRun
}
