//
//  MachinesAction.swift
//  ZuttoEngine
//

/// Everything that can happen to the machines, to what is kept of them and to this
/// phone's key.
nonisolated enum MachinesAction: Equatable, Sendable {
    /// The two files were read.
    case filesRead(machines: Kept<[MachineRecord]>, hosts: Kept<[KnownHost]>)

    /// A file was written, or was not.
    case wrote(KeptFile, succeeded: Bool)

    /// The person entered a new machine, under an id made for it: it is tried, in
    /// place of any other that is only being tried, and not saved.
    case add(Machine.ID, MachineDraft)

    /// The person saves the machine that is being tried, though it was not connected.
    case save(Machine.ID)

    /// The person saved a machine they edited.
    case change(Machine.ID, to: MachineDraft)

    case remove(Machine.ID)

    /// The person gives up what cannot be read, and begins anew.
    case startOver

    /// The keychain was asked for this phone's key: its line, or that what is kept is
    /// of no use (`unreadable`).
    case keyRead(Kept<String>)

    /// The person asks for another key.
    case makeNewKey

    /// A key was to be made and kept: its line; `closed` when it could not be made or
    /// kept now, as on a phone that was locked meanwhile; `unreadable` when this phone
    /// makes no key at all.
    case keyMade(Kept<String>)

    /// The keychain was asked for the installation's id.
    case installationRead(Kept<String>)

    /// An id was made for this installation and kept. `nil` when it could not be.
    case installationMade(String?)

    /// An id was made for this run alone.
    case runNamed(String)
}
