//
//  LogoutFate.swift
//  Zutto Agent
//

import Foundation
import ZuttoRelay

/// Whether the agent of a Linux machine, and with it every session it holds, ends when
/// the person logs out there: where systemd's login manager (logind) stops what a
/// login started. The agent is started by a connection, and so runs where that
/// connection's login put it, as its control group says (`/proc/self/cgroup`).
///
/// | The agent's control group | What is asked | Fate |
/// |---|---|---|
/// | a login's own, `…/session-<id>.scope` (or a group under it) | logind: it ends this user's processes at logout | ends at logout |
/// | a login's own | logind: it does not | stays |
/// | the user's manager, `…/user@<uid>.service/…` | no lingering for the user | ends at logout: logind stops the manager after the last login |
/// | the user's manager | lingering | stays |
/// | anything else: no systemd, a system service, a container's root | nothing | stays |
/// | a login's own, and logind cannot be asked or did not answer in time | | not known |
///
/// logind ends a user's processes at logout as its own `manager_shall_kill` decides:
/// never for root while `KillExcludeUsers` is empty, never for a user that list
/// names; otherwise, when `KillOnlyUsers` names anyone, for those users alone, even
/// with `KillUserProcesses` off; and for the others as `KillUserProcesses` says. What
/// cannot be told is never said as a fate: no warning rather than a wrong one.
nonisolated enum LogoutFate: Equatable, Sendable {
    case endsAtLogout
    case stays
    case notKnown

    /// Where the agent runs, as its control group says.
    enum Place: Equatable, Sendable {
        /// The scope of the login whose connection started it.
        case loginScope

        /// Under the user's own service manager.
        case userManager

        /// Anywhere else.
        case elsewhere
    }

    /// What logind says of ending a user's processes at logout: its manager's
    /// `KillUserProcesses`, `KillOnlyUsers` and `KillExcludeUsers`.
    struct Killing: Equatable, Sendable {
        var killUserProcesses: Bool
        var onlyUsers: [String] = []
        var excludeUsers: [String] = []

        /// Whether logind ends the processes of the user of this name and number at
        /// logout, in the order its `manager_shall_kill` asks.
        func holds(for user: String, uid: UInt32) -> Bool {
            if uid == 0 && excludeUsers.isEmpty {
                false
            } else if excludeUsers.contains(user) {
                false
            } else if !onlyUsers.isEmpty {
                onlyUsers.contains(user)
            } else {
                killUserProcesses
            }
        }
    }

    /// The fate of an agent in this place, with what was asked for it: logind's
    /// answer, or `nil` when it gave none, and whether the user lingers.
    static func of(place: Place, killing: Killing?, user: String, uid: UInt32, lingers: Bool) -> LogoutFate {
        switch place {
        case .loginScope:
            guard let killing else {
                return .notKnown
            }

            return killing.holds(for: user, uid: uid) ? .endsAtLogout : .stays

        case .userManager:
            return lingers ? .stays : .endsAtLogout

        case .elsewhere:
            return .stays
        }
    }
}

nonisolated extension LogoutFate.Place {
    /// The place a process's control groups say, as `/proc/<pid>/cgroup` has them:
    /// the unified one (`0::<path>`), or else systemd's own (`<n>:name=systemd:<path>`).
    /// A path under the user's manager is that, also in a scope of its own there; a
    /// login's scope is a `session-<id>.scope` under the user's slice, also with a
    /// group of its own under it.
    init(controlGroups text: String) {
        let lines = text.split(separator: "\n")
        let path = lines.first { $0.hasPrefix("0::") }.map { $0.dropFirst(3) }
            ?? lines.lazy.compactMap { line -> Substring? in
                let fields = line.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false)

                return fields.count == 3 && fields[1] == "name=systemd" ? fields[2] : nil
            }.first

        let parts = (path ?? "").split(separator: "/")

        if parts.contains(where: { $0.hasPrefix("user@") && $0.hasSuffix(".service") }) {
            self = .userManager
        } else if let scope = parts.firstIndex(where: { $0.hasPrefix("session-") && $0.hasSuffix(".scope") }), parts[..<scope].contains("user.slice") {
            self = .loginScope
        } else {
            self = .elsewhere
        }
    }
}

nonisolated extension LogoutFate.Killing {
    /// logind's three properties as `busctl get-property` prints them, one line each
    /// in the order asked, or `nil` when they are not there as it prints them:
    ///
    /// ```
    /// b false
    /// as 0
    /// as 2 "root" "guest"
    /// ```
    init?(busctl output: String) {
        let lines = output.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }

        guard lines.count >= 3, let kill = Self.boolean(lines[0]), let only = Self.names(lines[1]), let exclude = Self.names(lines[2]) else {
            return nil
        }

        self.init(killUserProcesses: kill, onlyUsers: only, excludeUsers: exclude)
    }

    private static func boolean(_ line: String) -> Bool? {
        switch line {
        case "b true": true
        case "b false": false
        default: nil
        }
    }

    /// The names of an `as` line: its count, then each name in double quotes. A
    /// user's name has no quote or backslash in it.
    private static func names(_ line: String) -> [String]? {
        guard line.hasPrefix("as "), let count = Int(line.dropFirst(3).prefix { $0.isNumber }) else {
            return nil
        }

        let names = line.split(separator: "\"", omittingEmptySubsequences: false)
            .enumerated()
            .filter { $0.offset % 2 == 1 }
            .map { String($0.element) }

        return names.count == count ? names : nil
    }
}
