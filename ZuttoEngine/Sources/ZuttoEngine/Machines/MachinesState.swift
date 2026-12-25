//
//  MachinesState.swift
//  ZuttoEngine
//

/// The machines, whether they are kept, and this phone's key.
nonisolated struct MachinesState: Equatable, Sendable {
    /// The machines, in the order they were added.
    var records: [MachineRecord] = []

    /// The host keys the person trusted, one for each place a machine is listed at.
    var hosts: [KnownHost] = []

    /// The files that are there and were not read, each with why. While there is any,
    /// no machine and no host key is shown, and nothing is written.
    var unreadable: [KeptFile: Unreadable] = [:]

    /// The files that do not say what is shown, as their last writing failed.
    var unsaved: Set<KeptFile> = []

    var phoneKey = PhoneKeyState.awaited

    /// Whether the keychain is being asked for the key now, so that it is not asked twice.
    var isReadingKey = false

    /// What sessions tell this app from another Zutto by, once per phone; `nil` until
    /// the keychain handed it out.
    var installation: String?

    /// Whether the keychain is being asked for that id now.
    var isReadingInstallation = false

    /// An id for this run alone, where the keychain handed out none and none could be
    /// kept: the sessions then take the app for another after its next launch, and
    /// nothing else comes of it. `nil` while the keychain was not asked, and when it
    /// answered with the id it keeps before any was needed.
    var run: String?

    /// A file that is broken or a newer app's counts before one the phone did not hand
    /// out now: the person can do something about the first.
    var storage: Storage {
        if unreadable.values.contains(where: { $0 != .closed }) {
            return .unreadable(isFromANewerApp: unreadable.values.contains(.newer))
        }

        if !unreadable.isEmpty {
            return .notReadableNow
        }

        return unsaved.isEmpty ? .ready : .notSaved
    }

    func record(_ id: Machine.ID) -> MachineRecord? {
        records.first { $0.id == id }
    }

    /// The host key that is trusted at a place, as its line.
    func hostKey(at place: HostPlace) -> String? {
        hosts.first { $0.place == place }?.key
    }
}
