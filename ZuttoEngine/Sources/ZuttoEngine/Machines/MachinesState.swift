//
//  MachinesState.swift
//  ZuttoEngine
//

/// The machines, whether they are kept, and this phone's key.
nonisolated struct MachinesState: Equatable, Sendable {
    /// The machines, in the order they were added, the one that is only being tried
    /// among them.
    var records: [MachineRecord] = []

    /// The machine the person entered and that is not saved: it is connected to as any
    /// other, and is in no list and in no file until it was connected once or the
    /// person saves it all the same. There is one at most.
    var tried: Machine.ID?

    /// The host keys the person trusted, one for each place a machine is listed at.
    var hosts: [KnownHost] = []

    /// The files that are there and were not read, each with why. While there is any,
    /// no machine and no host key is shown, and nothing is written.
    var unreadable: [KeptFile: Unreadable] = [:]

    /// Whether the list was read in this run, so that a machine that is not in it is not
    /// there.
    var isRead = false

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

    /// The machines that are saved: those of the list, and of its file.
    var saved: [MachineRecord] {
        records.filter { $0.id != tried }
    }

    /// The host keys of the places a saved machine is at: those of their file.
    var savedHosts: [KnownHost] {
        let places = Set(saved.map(\.place))

        return hosts.filter { places.contains($0.place) }
    }

    /// The host key that is trusted at a place, as its line.
    func hostKey(at place: HostPlace) -> String? {
        hosts.first { $0.place == place }?.key
    }
}
