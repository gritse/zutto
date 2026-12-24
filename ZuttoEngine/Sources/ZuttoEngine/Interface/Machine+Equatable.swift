//
//  Machine+Equatable.swift
//  ZuttoEngine
//

// A machine is `Equatable`, by being the same object, for `.animation(_:value:)` and
// `.onChange(of:)`. It is not `Hashable`: a navigation path takes ids, and
// `NavigationLink(value: machine)` does not compile.

extension Machine: Equatable {
    public nonisolated static func == (one: Machine, other: Machine) -> Bool {
        one === other
    }
}
