//
//  ListsEffect.swift
//  ZuttoEngine
//

/// What keeping the machines' lists asks for, each in a file of its own.
nonisolated enum ListsEffect: Equatable, Sendable {
    /// Read what is kept of these machines. The answer is `savedListsRead`.
    case read([Machine.ID])

    case write(Machine.ID, SavedList)

    /// Delete what is kept of a machine that went, or may be another now.
    case remove(Machine.ID)
}
