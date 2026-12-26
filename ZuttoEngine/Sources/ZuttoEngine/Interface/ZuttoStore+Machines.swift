//
//  ZuttoStore+Machines.swift
//  ZuttoEngine
//

// Nothing here waits or throws. What was done is in the list when the function
// returns. If the phone could not write it down, `storage` says `.notSaved`.
//
// One exception, for whoever calls from inside an observation's own change, as the
// `onChange` of `withObservationTracking`, which is told before the value is there:
// the store is writing its objects then, so what is asked is done right after that
// writing, when the function has returned. `add` cannot say yet whether the machine
// was added, and answers `nil` although it may be. A view's action, `onChange(of:)`
// and `task` are not inside such a change.
extension ZuttoStore {
    /// What will not do, by field; empty when it can be saved. Cheap: ask it in `body`, which is then drawn again
    /// when a machine comes, goes or changes under the form.
    public func problems(in draft: MachineDraft, editing id: Machine.ID? = nil) -> [MachineDraft.Field: MachineDraft.Problem] {
        // Read from the objects, which are observed, and not from the state, which is not.
        draft.problems(among: machines.map(MachineRecord.init), editing: id)
    }

    /// Tries a new machine: it is `newMachine`, and how connecting to it goes is its `standing`. It is saved, with the host
    /// key that was trusted, once it is connected, or by `save`; before, it is in no list and in no file, and `remove`
    /// leaves nothing of it. One is tried at a time: another takes its place. `nil`: it has problems, or the list cannot be
    /// read, and nothing is tried. (Also `nil` from inside an observation's change: see above.)
    @discardableResult public func add(_ draft: MachineDraft) -> Machine.ID? {
        let id = newMachineID()

        send(.machines(.add(id, draft)))

        return state.machines.record(id).map(\.id)
    }

    /// Saves the machine that is being tried though it was not connected, as one that is asleep now. Any other is saved
    /// already.
    public func save(_ id: Machine.ID) {
        send(.machines(.save(id)))
    }

    /// Saves a machine that was edited, and connects anew when it is reached elsewhere or as another user now. `false`:
    /// it has problems, is gone, or the list cannot be read, and nothing was changed.
    @discardableResult public func change(_ id: Machine.ID, to draft: MachineDraft) -> Bool {
        guard state.machines.unreadable.isEmpty, state.machines.record(id) != nil, problems(in: draft, editing: id).isEmpty else {
            return false
        }

        send(.machines(.change(id, to: draft)))

        return true
    }

    /// Forgets a machine and, unless another entry uses it, its host key. Its sessions run on.
    public func remove(_ id: Machine.ID) {
        send(.machines(.remove(id)))
    }

    /// Trusts the key the person was shown, and connects. If the machine shows another one by now, nothing happens.
    public func trust(_ question: HostKeyQuestion) {
        send(.connections(.trust(question)))
    }

    /// Makes another key for this phone. Every machine then needs the new line. While the key there is, is not handed
    /// out yet, it asks for that one again and makes none.
    public func makeNewPhoneKey() {
        send(.machines(.makeNewKey))
    }
}
