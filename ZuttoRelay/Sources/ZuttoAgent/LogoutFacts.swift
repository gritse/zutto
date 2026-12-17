//
//  LogoutFacts.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// What the agent's fate at logout (`LogoutFate`) is worked out from, read from the
/// system: the agent's control groups, the user, whether the user lingers, and what
/// logind says of ending a user's processes. A test hands in values.
nonisolated protocol LogoutFacts: Sendable {
    /// The agent's control groups, as `/proc/self/cgroup` has them, or `nil` where
    /// there are none to read.
    func controlGroups() -> String?

    /// The user the agent runs as: the name and the number, or `nil` for a user the
    /// machine's list of accounts does not have.
    func user() -> (name: String, uid: UInt32)?

    /// Whether logind keeps the user's manager after the last login
    /// (`loginctl enable-linger`).
    func lingers(_ user: String) -> Bool

    /// What logind says of ending a user's processes at logout, or `nil` when it
    /// cannot be asked or does not answer within the limit.
    func killing(within limit: Duration) async -> LogoutFate.Killing?
}

nonisolated extension LogoutFacts {
    /// The agent's fate at logout: logind is asked only for a login's scope, and the
    /// lingering only for the user's manager.
    func fate(within limit: Duration) async -> LogoutFate {
        let place = LogoutFate.Place(controlGroups: controlGroups() ?? "")

        guard place != .elsewhere, let user = user() else {
            return place == .elsewhere ? .stays : .notKnown
        }

        let killing = place == .loginScope ? await killing(within: limit) : nil

        return LogoutFate.of(place: place, killing: killing, user: user.name, uid: user.uid, lingers: place == .userManager && lingers(user.name))
    }
}

/// The facts as the system has them: the files that say them, and logind asked with
/// `busctl`, looked for in the system's own folders alone.
nonisolated struct SystemLogoutFacts: LogoutFacts {
    /// Where `busctl` is looked for, in order.
    static let busctlPlaces = ["/usr/bin/busctl", "/bin/busctl"]

    /// What `busctl` is asked: logind's manager's three properties.
    static let busctlArguments = [
        "get-property", "org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager",
        "KillUserProcesses", "KillOnlyUsers", "KillExcludeUsers",
    ]

    /// Where logind marks the users that linger.
    static let lingerFolder = "/var/lib/systemd/linger"

    func controlGroups() -> String? {
        (try? String(contentsOfFile: "/proc/self/cgroup", encoding: .utf8))
    }

    func user() -> (name: String, uid: UInt32)? {
        HostAccount.current.map { ($0.name, UInt32(getuid())) }
    }

    func lingers(_ user: String) -> Bool {
        FileManager.default.fileExists(atPath: Self.lingerFolder + "/" + user)
    }

    func killing(within limit: Duration) async -> LogoutFate.Killing? {
        guard let busctl = Self.busctlPlaces.first(where: FileManager.default.isExecutableFile(atPath:)) else {
            return nil
        }

        let output = await ProgramOutput.of(busctl, arguments: Self.busctlArguments, environment: [:], within: limit)

        return output.flatMap { LogoutFate.Killing(busctl: String(decoding: $0, as: UTF8.self)) }
    }
}

/// The fate at logout as `hello` on the agent's socket says it: looked at when a
/// `hello` is answered, at most once a minute, by one look at a time, which every
/// `hello` that comes meanwhile waits for.
@MainActor
final class LogoutLook {
    /// How long a look is taken as it is.
    nonisolated static let usualInterval = Duration.seconds(60)

    /// How long logind has to answer.
    nonisolated static let logindLimit = Duration.seconds(2)

    private let facts: any LogoutFacts
    private let interval: Duration
    private var last: (at: ContinuousClock.Instant, fate: LogoutFate)?
    private var underWay: Task<LogoutFate, Never>?

    init(facts: any LogoutFacts, interval: Duration = usualInterval) {
        self.facts = facts
        self.interval = interval
    }

    /// The fate, as it was looked at within the interval, or looked at now.
    func fate() async -> LogoutFate {
        if let last, ContinuousClock.now - last.at < interval {
            return last.fate
        }

        if let underWay {
            return await underWay.value
        }

        let facts = facts
        let look = Task {
            await facts.fate(within: Self.logindLimit)
        }

        underWay = look

        let fate = await look.value

        last = (ContinuousClock.now, fate)
        underWay = nil

        return fate
    }

    /// What `hello` says of it: that the sessions end at logout, or nothing.
    func endsAtLogout() async -> Bool? {
        await fate() == .endsAtLogout ? true : nil
    }
}
