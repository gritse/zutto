//
//  NotifyingMachine.swift
//  ZuttoEngine
//

/// Where a machine stands with telling this phone what happens on it.
public nonisolated struct NotifyingMachine: Equatable, Identifiable, Sendable {
    public let id: Machine.ID
    public let name: String
    public let state: State

    /// The message the person asked it for last (`ZuttoStore.testNotifications(from:)`), which says more than `state`
    /// while there is one.
    public let test: Test?

    /// Whether it can be asked for a message now: it is connected, tells this phone, and none is on its way.
    public let canTest: Bool

    /// Whether it goes by the rules as they are now (`Notifications.rules`).
    public let rules: Rules

    public init(id: Machine.ID, name: String, state: State, test: Test? = nil, canTest: Bool = false, rules: Rules = .has) {
        self.id = id
        self.name = name
        self.state = state
        self.test = test
        self.canTest = canTest
        self.rules = rules
    }

    public enum Rules: Sendable, CaseIterable {
        case has

        /// It is being told.
        case hears

        /// It is not connected, and goes by the ones before until it is.
        case atNextConnection

        /// Zutto there knows of no rules: it needs an update.
        case tooOld

        /// It does not tell this phone at all (`State.notOn`).
        case notOn
    }

    public enum State: Hashable, Sendable {
        /// It tells this phone, also while it is not connected.
        case on

        /// It is being asked to.
        case turningOn

        /// It is not connected, and hears of it when it is.
        case atNextConnection

        /// Zutto there does not know of notifications: it needs an update.
        case tooOld

        /// It does not reach Zutto's push server, or has nothing to know a server by.
        case serverNotReached
        case noCertificates

        /// The last message was not sent.
        case lastNotSent

        /// It does not tell this phone, with its own words where it said why. Only the first 64 machines do.
        case notOn(said: String?)

        /// It is that machine, listed before it, under another name: that one tells.
        case sameAs(name: String)
    }

    public enum Test: Hashable, Sendable {
        /// Zutto there tries to send it.
        case sending

        /// It was sent, and has not come yet.
        case sent
        case arrived

        /// It was sent and did not come within half a minute.
        case late

        /// It was not sent, with the machine's own words where it said why.
        case notSent(said: String?)
    }
}
