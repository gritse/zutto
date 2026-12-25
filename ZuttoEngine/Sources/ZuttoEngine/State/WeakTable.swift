//
//  WeakTable.swift
//  ZuttoEngine
//

/// Objects by id, held weakly: a thing that comes back gets the object it had, as
/// long as anybody still holds that one, and the first who lets go of one that went
/// frees it. So one id has one object in the whole run, and never two that live.
struct WeakTable<ID: Hashable, Object: AnyObject> {
    private struct Held {
        weak var object: Object?
    }

    private var held: [ID: Held] = [:]

    /// How many entries the table had when it was last swept of those whose object
    /// is gone.
    private var swept = 0

    /// How many ids the table has, those whose objects went and were not swept yet
    /// among them.
    var count: Int {
        held.count
    }

    subscript(id: ID) -> Object? {
        held[id]?.object
    }

    /// The objects that live.
    var objects: [Object] {
        held.values.compactMap(\.object)
    }

    /// The object of an id: the one there is, or the one that is made for it now.
    mutating func object(of id: ID, make: () -> Object) -> Object {
        if let object = held[id]?.object {
            return object
        }

        let object = make()

        held[id] = Held(object: object)
        sweep()

        return object
    }

    /// Takes out the entries whose objects are gone, once the table has grown to
    /// twice what it had after the last time: so it stays as large as what lives.
    private mutating func sweep() {
        guard held.count > max(swept * 2, 64) else {
            return
        }

        held = held.filter { $0.value.object != nil }
        swept = held.count
    }
}
