//
//  LogoutFateTests.swift
//  ZuttoTests
//

import Foundation
import Synchronization
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Whether the agent's sessions end at logout, from its control group and what logind
/// says, as a table; what the system's files and `busctl` print, as read; and how
/// `hello` says it, looked at no more than once a minute.
@MainActor
struct LogoutFateTests {
    private nonisolated static let ownScope = "0::/user.slice/user-1000.slice/session-c15.scope\n"

    // MARK: The table

    @Test(arguments: [
        // A login's scope: logind's `KillUserProcesses` for this user decides.
        (LogoutFate.Place.loginScope, LogoutFate.Killing(killUserProcesses: true), "me", UInt32(1000), false, LogoutFate.endsAtLogout),
        (.loginScope, LogoutFate.Killing(killUserProcesses: false), "me", 1000, false, .stays),
        (.loginScope, LogoutFate.Killing(killUserProcesses: true, excludeUsers: ["me"]), "me", 1000, false, .stays),
        (.loginScope, LogoutFate.Killing(killUserProcesses: true, onlyUsers: ["other"]), "me", 1000, false, .stays),
        (.loginScope, LogoutFate.Killing(killUserProcesses: true, onlyUsers: ["other", "me"]), "me", 1000, false, .endsAtLogout),
        // A user `KillOnlyUsers` names is ended also with `KillUserProcesses` off.
        (.loginScope, LogoutFate.Killing(killUserProcesses: false, onlyUsers: ["me"]), "me", 1000, false, .endsAtLogout),
        (.loginScope, LogoutFate.Killing(killUserProcesses: true, onlyUsers: ["me"], excludeUsers: ["me"]), "me", 1000, false, .stays),
        // Root is spared while `KillExcludeUsers` is empty, and is not once it names anyone.
        (.loginScope, LogoutFate.Killing(killUserProcesses: true), "root", 0, false, .stays),
        (.loginScope, LogoutFate.Killing(killUserProcesses: true, excludeUsers: ["guest"]), "root", 0, false, .endsAtLogout),
        (.loginScope, LogoutFate.Killing(killUserProcesses: true, excludeUsers: ["root"]), "root", 0, false, .stays),
        // Lingering keeps no login's scope.
        (.loginScope, LogoutFate.Killing(killUserProcesses: true), "me", 1000, true, .endsAtLogout),
        // The user's manager: lingering decides.
        (.userManager, nil, "me", 1000, false, .endsAtLogout),
        (.userManager, nil, "me", 1000, true, .stays),
        // Anywhere else nothing ends it.
        (.elsewhere, nil, "me", 1000, false, .stays),
        (.elsewhere, LogoutFate.Killing(killUserProcesses: true), "me", 1000, false, .stays),
    ] as [(LogoutFate.Place, LogoutFate.Killing?, String, UInt32, Bool, LogoutFate)])
    func fateIsTheTables(place: LogoutFate.Place, killing: LogoutFate.Killing?, user: String, uid: UInt32, lingers: Bool, fate: LogoutFate) {
        #expect(LogoutFate.of(place: place, killing: killing, user: user, uid: uid, lingers: lingers) == fate)
    }

    /// A login's scope whose logind did not answer is not known: no warning.
    @Test func loginScopeWithoutLogindsAnswerIsNotKnown() {
        #expect(LogoutFate.of(place: .loginScope, killing: nil, user: "me", uid: 1000, lingers: false) == .notKnown)
    }

    // MARK: What the system says

    @Test(arguments: [
        // systemd's unified hierarchy, from an `ssh` command and under the manager.
        (ownScope, LogoutFate.Place.loginScope),
        ("0::/user.slice/user-1000.slice/user@1000.service/app.slice/run-r3f.scope\n", .userManager),
        ("0::/user.slice/user-1000.slice/user@1000.service/app.slice/zutto.service\n", .userManager),
        // A group of its own under a login's scope is still in that scope.
        ("0::/user.slice/user-1000.slice/session-4.scope/zutto\n", .loginScope),
        // The older hierarchy: systemd's own line.
        ("12:pids:/user.slice/user-1000.slice\n1:name=systemd:/user.slice/user-1000.slice/session-3.scope\n", .loginScope),
        // OpenRC (Alpine), a system service, a container's root, nothing.
        ("0::/openrc.sshd\n", .elsewhere),
        ("0::/system.slice/ssh.service\n", .elsewhere),
        ("0::/\n", .elsewhere),
        ("", .elsewhere),
        // A scope that is no login's.
        ("0::/system.slice/session-1.scope\n", .elsewhere),
    ])
    func placeIsReadFromTheControlGroups(text: String, place: LogoutFate.Place) {
        #expect(LogoutFate.Place(controlGroups: text) == place)
    }

    /// `busctl get-property` of logind's three, as it prints them.
    @Test(arguments: [
        ("b false\nas 0\nas 0\n", LogoutFate.Killing(killUserProcesses: false)),
        ("b true\nas 0\nas 0\n", LogoutFate.Killing(killUserProcesses: true)),
        ("b true\nas 2 \"alice\" \"bob\"\nas 1 \"root\"\n", LogoutFate.Killing(killUserProcesses: true, onlyUsers: ["alice", "bob"], excludeUsers: ["root"])),
    ])
    func logindsAnswerIsRead(output: String, killing: LogoutFate.Killing) {
        #expect(LogoutFate.Killing(busctl: output) == killing)
    }

    @Test(arguments: ["", "b false\n", "Failed to get property KillUserProcesses: Connection refused\n", "s \"yes\"\nas 0\nas 0\n", "b true\nas 2 \"alice\"\nas 0\n"])
    func whatIsNotLogindsAnswerIsNone(output: String) {
        #expect(LogoutFate.Killing(busctl: output) == nil)
    }

    // MARK: The look

    /// logind is asked only for a login's scope, and only for as long as a minute
    /// says; one look at a time, which every `hello` meanwhile waits for.
    @Test func logindIsAskedForALoginsScopeAtMostOnceAMinute() async {
        let facts = FakeLogoutFacts(groups: Self.ownScope, killing: LogoutFate.Killing(killUserProcesses: true))
        let look = LogoutLook(facts: facts)

        async let first = look.endsAtLogout()
        async let second = look.endsAtLogout()

        #expect(await [first, second] == [true, true])
        #expect(await look.endsAtLogout() == true)
        #expect(facts.asked == 1)

        let soon = LogoutLook(facts: facts, interval: .zero)

        #expect(await soon.endsAtLogout() == true)
        #expect(await soon.endsAtLogout() == true)
        #expect(facts.asked == 3)
    }

    @Test func nothingIsAskedWhereNothingEndsTheAgent() async {
        let facts = FakeLogoutFacts(groups: "0::/openrc.sshd\n", killing: LogoutFate.Killing(killUserProcesses: true))

        #expect(await facts.fate(within: .seconds(1)) == .stays)
        #expect(await LogoutLook(facts: facts).endsAtLogout() == nil)
        #expect(facts.asked == 0)
    }

    @Test func aScopeWhoseLogindDoesNotAnswerSaysNothing() async {
        let facts = FakeLogoutFacts(groups: Self.ownScope, killing: nil)

        #expect(await facts.fate(within: .seconds(1)) == .notKnown)
        #expect(await LogoutLook(facts: facts).endsAtLogout() == nil)
    }

    @Test func theUsersManagerWithoutLingeringEndsAtLogout() async {
        let manager = "0::/user.slice/user-1000.slice/user@1000.service/app.slice/zutto.service\n"

        #expect(await FakeLogoutFacts(groups: manager, lingers: false).fate(within: .seconds(1)) == .endsAtLogout)
        #expect(await FakeLogoutFacts(groups: manager, lingers: true).fate(within: .seconds(1)) == .stays)
    }

    // MARK: `hello`

    /// The agent's `hello` says that its sessions end at logout, also when asked
    /// again on the same connection; an agent where they do not leaves it out.
    @Test func helloSaysThatTheSessionsEndAtLogout() async throws {
        let daemon = try ServedCatalog()

        daemon.catalog.logout = LogoutLook(facts: FakeLogoutFacts(groups: Self.ownScope, killing: LogoutFate.Killing(killUserProcesses: true)))

        let peer = try CatalogPeer(socket: daemon.agentSocket)

        var again = CatalogRequest.hello()

        again.id = 5

        #expect(await peer.hello()?.endsAtLogout == true)
        #expect(await peer.ask(again)?.endsAtLogout == true)

        daemon.catalog.logout = LogoutLook(facts: FakeLogoutFacts(groups: Self.ownScope, killing: LogoutFate.Killing(killUserProcesses: false)))

        let other = try CatalogPeer(socket: daemon.agentSocket)
        let hello = await other.hello()

        #expect(hello != nil)
        #expect(hello?.endsAtLogout == nil)

        await daemon.end()
    }
}

/// What the system says of the agent's fate at logout, as a test has it, with how
/// many times logind was asked.
nonisolated final class FakeLogoutFacts: LogoutFacts {
    private let groups: String?
    private let lingering: Bool
    private let answer: LogoutFate.Killing?
    private let count = Mutex(0)

    init(groups: String?, killing: LogoutFate.Killing? = nil, lingers: Bool = false) {
        self.groups = groups
        self.lingering = lingers
        answer = killing
    }

    var asked: Int {
        count.withLock { $0 }
    }

    func controlGroups() -> String? {
        groups
    }

    func user() -> (name: String, uid: UInt32)? {
        ("me", 1000)
    }

    func lingers(_ user: String) -> Bool {
        lingering
    }

    func killing(within limit: Duration) async -> LogoutFate.Killing? {
        count.withLock { $0 += 1 }

        // A moment, for a second look to come while the first is under way.
        try? await Task.sleep(for: .milliseconds(50))

        return answer
    }
}
