//
//  Route.swift
//  ZuttoEngineDemo
//

import ZuttoEngine

/// Where the list leads. A machine is named by its id: a path never holds an object,
/// which may be gone by the time the path is walked.
enum Route: Hashable {
    case machine(Machine.ID)
    case phoneKey
}
