//
//  MobileState+PushNames.swift
//  ZuttoEngine
//

internal import Foundation
internal import ZuttoClient
internal import ZuttoPush

// One computer that is listed under several names, as at home and away from it: its agent is
// the same whichever is reached, and is to tell this phone once.

nonisolated extension MobileState {
    /// The names of the computer that this one is a name of, in the list's order; the one alone
    /// where there are no others.
    func names(of id: Machine.ID, sameAs: [Machine.ID: Machine.ID]) -> [Machine.ID] {
        guard !sameAs.isEmpty else {
            return [id]
        }

        let first = sameAs[id] ?? id
        let names = machines.saved.map(\.id).filter { (sameAs[$0] ?? $0) == first }

        return names.isEmpty ? [id] : names
    }

    /// Whether a machine's agent is known to have taken this phone, under this name's keys.
    func isTold(_ id: Machine.ID) -> Bool {
        push.shared.machines.first { $0.machine == id.rawValue }.map { push.told[$0.phone.uuidString] != nil } == true
    }

    /// The name of a computer under which its agent tells this phone: the one that it took last;
    /// before it took any, the first that is connected, which is being told; and otherwise the
    /// first.
    func teller(among names: [Machine.ID]) -> Machine.ID? {
        names.first(where: isTold) ?? names.first(where: takesChanges) ?? names.first
    }

    /// For each machine that is listed under several names, the one that tells this phone.
    func tellers(sameAs: [Machine.ID: Machine.ID]) -> [Machine.ID: Machine.ID] {
        var tellers: [Machine.ID: Machine.ID] = [:]

        for first in Set(sameAs.values) {
            let names = names(of: first, sameAs: sameAs)

            for name in names {
                tellers[name] = teller(among: names)
            }
        }

        return tellers
    }
}
