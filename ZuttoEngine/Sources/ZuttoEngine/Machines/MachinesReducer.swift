//
//  MachinesReducer.swift
//  ZuttoEngine
//

/// Applies an action to the machines, to what is kept of them and to this phone's key.
///
/// A change is in the state at once, and its file is written behind it: one whose
/// writing fails is `unsaved`, and is written again with the next change. While a file
/// cannot be read, nothing is added or changed, so that it is never written over.
///
/// - Returns: The effects, and what changed for the connections to follow: the
///   machines to log in to, those that went, and what happened to the key.
nonisolated func machinesReduce(
    machines: inout MachinesState,
    action: MachinesAction
) -> (effects: [MachinesEffect], changes: MachineChanges) {
    var changes = MachineChanges()

    switch action {
    case .filesRead(let records, let hosts):
        let before = machines.records.map(\.id)

        machines.unreadable = [:]
        machines.tried = nil
        machines.note(records, of: .machines)
        machines.note(hosts, of: .knownHosts)

        machines.isRead = machines.unreadable.isEmpty

        if machines.isRead {
            machines.records = records.found ?? []
            machines.hosts = hosts.found ?? []
        } else {
            machines.records = []
            machines.hosts = []
        }

        let after = machines.records.map(\.id)

        changes.gone = before.filter { !after.contains($0) }
        changes.toConnect = after.filter { !before.contains($0) }

    case .wrote(let file, let succeeded):
        if succeeded {
            machines.unsaved.remove(file)
        } else {
            machines.unsaved.insert(file)
        }

    case .add(let id, let draft):
        guard machines.unreadable.isEmpty,
              machines.record(id) == nil,
              draft.problems(among: machines.saved).isEmpty,
              let record = draft.record(id: id) else {
            break
        }

        changes.gone = machines.tried.map { [$0] } ?? []
        machines.records = machines.saved + [record]
        machines.tried = id
        _ = machines.forgetUnusedHosts()
        changes.toConnect = [id]

    case .save(let id):
        return (machines.save(id), changes)

    case .change(let id, let draft):
        guard machines.unreadable.isEmpty,
              let index = machines.records.firstIndex(where: { $0.id == id }),
              draft.problems(among: machines.saved, editing: id).isEmpty,
              let record = draft.record(id: id),
              record != machines.records[index] else {
            break
        }

        let old = machines.records[index]

        machines.records[index] = record

        if !record.isReachedAs(old) {
            changes.toConnect = [id]
        } else if record.system != old.system {
            changes.otherSystem = [id]
        }

        let forgot = machines.forgetUnusedHosts()

        guard machines.tried != id else {
            break
        }

        return (machines.writes(of: forgot ? [.machines, .knownHosts] : [.machines]), changes)

    case .remove(let id):
        guard machines.record(id) != nil else {
            break
        }

        machines.records.removeAll { $0.id == id }
        changes.gone = [id]

        let forgot = machines.forgetUnusedHosts()

        // Nothing was written of a machine that was only tried.
        guard machines.tried != id else {
            machines.tried = nil

            break
        }

        return (machines.writes(of: forgot ? [.machines, .knownHosts] : [.machines]), changes)

    // Only a file that is broken or a newer app's is set aside. One the phone did
    // not hand out now may be whole: it is read again, and never moved.
    case .startOver:
        guard !machines.unreadable.isEmpty else {
            break
        }

        let aside = machines.unreadable.filter { $0.value != .closed }.keys.sorted()

        return (aside.isEmpty ? [.readFiles] : [.setAside(aside)], changes)

    // An answer that nobody waits for any more changes nothing: the key is known
    // by now, or another one is being made.
    case .keyRead(let key):
        machines.isReadingKey = false

        guard machines.phoneKey == .awaited else {
            break
        }

        switch key {
        case .found(let line):
            machines.phoneKey = .ready(line: line)
            changes.key = .settled

        case .missing:
            machines.phoneKey = .making

            return ([.makeKey], changes)

        case .closed:
            machines.phoneKey = .awaited

        case .unreadable:
            machines.phoneKey = .unusable
            changes.key = .settled
        }

    case .makeNewKey:
        switch machines.phoneKey {
        // The keychain may hold a key it does not hand out now: it is asked again, and
        // only when it says that it has none is one made.
        case .awaited:
            return (machines.askingTheKeychainAgain(), changes)

        case .making:
            break

        case .ready, .unusable:
            machines.phoneKey = .making
            changes.key = .renewed

            return ([.makeKey], changes)
        }

    case .keyMade(let made):
        guard machines.phoneKey == .making else {
            break
        }

        switch made {
        case .found(let line):
            machines.phoneKey = .ready(line: line)
            changes.key = .settled

        // Not now is not never: the keychain is asked again when the app is in front,
        // and has the key from before, or none, and then one is made.
        case .closed:
            machines.phoneKey = .awaited

        case .missing, .unreadable:
            machines.phoneKey = .unusable
            changes.key = .settled
        }

    case .installationRead(let id):
        machines.isReadingInstallation = false

        guard machines.installation == nil else {
            break
        }

        switch id {
        case .found(let id):
            machines.installation = id
            changes.zutto = machines.run == nil ? id : nil

        case .missing:
            return ([.makeInstallation], changes)

        // An id that is there and cannot be read is left alone: the next launch may
        // read it, and a new one would have the sessions take this app for another.
        // This run goes by an id of its own.
        case .closed, .unreadable:
            machines.installation = nil

            return (machines.run == nil ? [.nameThisRun] : [], changes)
        }

    case .installationMade(let id):
        machines.installation = id

        guard machines.run == nil else {
            break
        }

        guard let id else {
            return ([.nameThisRun], changes)
        }

        changes.zutto = id

    // The id a run began with stays its id: a session that was told one takes the
    // app under another for another Zutto.
    case .runNamed(let id):
        guard machines.run == nil else {
            break
        }

        machines.run = id
        changes.zutto = machines.installation == nil ? id : nil
    }

    return ([], changes)
}

nonisolated extension MachinesState {
    /// Saves the machine that is being tried, with its host key if one is trusted.
    ///
    /// - Returns: The effects that write them down; none for any other machine.
    mutating func save(_ id: Machine.ID) -> [MachinesEffect] {
        guard tried == id, let record = record(id) else {
            return []
        }

        tried = nil

        return writes(of: hostKey(at: record.place) == nil ? [.machines] : [.machines, .knownHosts])
    }

    /// Keeps a host key the person trusted, for a place that has none. A key that is
    /// kept is never replaced: it goes only with the last machine at its place.
    ///
    /// - Returns: The effects that write it down. None for the place of a machine that
    ///   is only being tried: its key is saved with it.
    mutating func keep(_ host: KnownHost) -> [MachinesEffect] {
        guard unreadable.isEmpty, hostKey(at: host.place) == nil else {
            return []
        }

        hosts.append(host)

        return savedHosts.contains(host) ? writes(of: [.knownHosts]) : []
    }

    /// Reads everything that is kept, as the store is made: the files at once, the
    /// key and the installation's id behind them.
    mutating func reading() -> [MachinesEffect] {
        [.readFiles] + askingTheKeychainAgain()
    }

    /// What is done again once the app is in front: whatever the phone did not do
    /// before, as while it was locked. A file it did not hand out is read, the
    /// keychain is asked, and a file whose writing failed is written.
    mutating func readingAgain() -> [MachinesEffect] {
        let files: [MachinesEffect] = unreadable.values.contains(.closed) ? [.readFiles] : []

        return files + askingTheKeychainAgain() + (unreadable.isEmpty ? writes(of: []) : [])
    }

    /// Asks the keychain for what it did not hand out yet and is not being asked for.
    mutating func askingTheKeychainAgain() -> [MachinesEffect] {
        var effects: [MachinesEffect] = []

        if phoneKey == .awaited, !isReadingKey {
            isReadingKey = true
            effects.append(.readKey)
        }

        if installation == nil, !isReadingInstallation {
            isReadingInstallation = true
            effects.append(.readInstallation)
        }

        return effects
    }

    /// Takes down why a file was not read, if it was not.
    fileprivate mutating func note<Value: Equatable & Sendable>(_ reading: Kept<Value>, of file: KeptFile) {
        switch reading {
        case .found, .missing:
            break
        case .closed:
            unreadable[file] = .closed
        case .unreadable(let isFromANewerApp):
            unreadable[file] = isFromANewerApp ? .newer : .broken
        }
    }

    /// Forgets the host keys of places no machine is listed at any more.
    ///
    /// - Returns: Whether any went.
    fileprivate mutating func forgetUnusedHosts() -> Bool {
        let places = Set(records.map(\.place))
        let used = hosts.filter { places.contains($0.place) }

        guard used != hosts else {
            return false
        }

        hosts = used

        return true
    }

    /// The effects that write these files, and with them every file whose last
    /// writing failed.
    fileprivate func writes(of files: Set<KeptFile>) -> [MachinesEffect] {
        files.union(unsaved).sorted().map { file in
            switch file {
            case .machines: .write(.machines(saved))
            case .knownHosts: .write(.knownHosts(savedHosts))
            }
        }
    }
}
