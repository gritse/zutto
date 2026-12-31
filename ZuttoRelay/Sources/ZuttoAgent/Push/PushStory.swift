//
//  PushStory.swift
//  Zutto Agent
//

/// What was said so far of one need (`PushNews`), so that each thing is said once: of each phone
/// that wants it, where it stands. Nothing is decided by it.
nonisolated struct PushStory: Equatable, Sendable {
    enum Phase: Equatable, Sendable {
        /// Nothing is said yet: it has to last for a while.
        case new

        case held
        case waits
        case freed
        case sending

        /// It was seen, dropped or told: nothing follows any more.
        case done
    }

    private(set) var phases: [String: Phase] = [:]

    /// The apps that were said to hold it from a phone, by the phone.
    private var holders: [String: Set<String>] = [:]

    /// Whether a phone waits to be told still.
    var isOpen: Bool {
        phases.values.contains { $0 != .done }
    }

    /// Goes on for a phone.
    ///
    /// - Returns: Whether that is news.
    mutating func go(to phase: Phase, for phone: String) -> Bool {
        guard phases[phone] != phase else {
            return false
        }

        phases[phone] = phase

        return true
    }

    /// It is held from a phone by these apps.
    ///
    /// - Returns: Whether that is news: it was not held, or none of the apps that were said to hold
    ///   it does any more.
    mutating func hold(from phone: String, by apps: Set<String>) -> Bool {
        let isNew = go(to: .held, for: phone)

        guard isNew || holders[phone]?.isDisjoint(with: apps) ?? true else {
            return false
        }

        holders[phone] = apps

        return true
    }

    mutating func leaveOut(_ phone: String) {
        phases[phone] = nil
        holders[phone] = nil
    }
}
