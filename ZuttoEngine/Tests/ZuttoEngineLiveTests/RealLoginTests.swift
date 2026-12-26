//
//  RealLoginTests.swift
//  ZuttoEngineLiveTests
//

#if os(macOS)
import Foundation
import Testing
@testable import ZuttoEngine
import ZuttoSSH

/// Logins for real: the engine as a screen uses it, over the network to an `sshd` of
/// the test's own on 127.0.0.1, with its two files in a folder of the test's own. Only
/// the keychain is played, in memory, and the key is a software key as the
/// Simulator's is.
@MainActor
@Suite(.serialized)
struct RealLoginTests {
    private let sshd: TestSSHD
    private let folder: URL
    private let store: ZuttoStore

    /// The store's two files are in the server's folder, which goes with the server,
    /// also when a test does not end as it should.
    init() async throws {
        sshd = try TestSSHD()
        folder = sshd.kept
        store = await Self.store(keeping: folder)
    }

    /// A store that connects over the network and keeps its files in the folder, with
    /// the app in front, once it has its key.
    private static func store(keeping folder: URL) async -> ZuttoStore {
        let store = ZuttoStore(services: .real(keeping: folder, limits: SSHLimits(connecting: .seconds(5), login: .seconds(5))))

        // After every action the state and the connections that carry it out say the same.
        store.afterSend = { [weak store] in
            for disagreement in store?.disagreements ?? [] {
                Issue.record("the state and the connections disagree: \(disagreement)")
            }
        }

        store.becameActive()
        await store.whenTheKeychainIsQuiet()

        return store
    }

    /// What a file in the folder says, if it is there.
    private func kept(_ file: KeptFile) -> Data? {
        try? Data(contentsOf: folder.appending(path: file.name))
    }

    private func draft(_ name: String = "This Mac", port: Int? = nil) -> MachineDraft {
        var draft = MachineDraft()

        draft.name = name
        draft.host = "127.0.0.1"
        draft.port = String(port ?? sshd.port)
        draft.user = sshd.user
        draft.system = .mac

        return draft
    }

    private var keyLine: String? {
        Self.keyLine(of: store)
    }

    private static func keyLine(of store: ZuttoStore) -> String? {
        if case .ready(let line) = store.phoneKey {
            return line
        }

        return nil
    }

    /// Waits until something holds on the main actor.
    private func eventually(within limit: Duration = .seconds(20), _ holds: () -> Bool) async -> Bool {
        let end = ContinuousClock.now + limit

        while !holds() {
            if ContinuousClock.now >= end {
                return false
            }

            try? await Task.sleep(for: .milliseconds(10))
        }

        return true
    }

    @Test func aMachineIsAddedTrustedRefusedGivenTheKeyAndConnected() async throws {
        let id = try #require(store.addAndSave(draft()))
        let machine = try #require(store.machine(id))

        // The machine shows its host key, and is asked for no login.
        #expect(await eventually { machine.standing != .connecting(.reaching) })

        let question = try #require(machine.hostKeyQuestion)

        #expect(machine.standing == .troubled(Trouble(.hostKeyUnknown)))
        #expect(question.shown == HostKey(kind: "ED25519", fingerprint: sshd.fingerprint))
        #expect(question.command == "ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub")
        #expect(!sshd.log.contains("userauth-request"))

        // Trusted, it refuses the key, which nobody put there yet.
        store.trust(question)

        #expect(await eventually { machine.standing != .connecting(.reaching) })
        #expect(machine.standing == .troubled(Trouble(.loginRefused)))
        #expect(machine.hostKey == question.shown)
        #expect(machine.hostKeyQuestion == nil)

        // With the key's line in `authorized_keys`, comment and all, it takes the login.
        try sshd.authorize([try #require(keyLine)])
        store.tryAgain(id)

        #expect(machine.standing == .connecting(.reaching))
        #expect(await eventually { machine.standing == .loggedInWithoutZutto })
        #expect(sshd.log.contains("Accepted publickey for \(sshd.user)"))
        #expect(store.storage == .ready)

        // Both files are written, in the formats they have, and the next launch reads them.
        #expect(KeptFormat.reading(try #require(kept(.machines)), as: MachinesFile.self).found?.records?.map(\.id) == [id])
        #expect(KeptFormat.reading(try #require(kept(.knownHosts)), as: KnownHostsFile.self).found?.known?.map(\.port) == [sshd.port])

        let next = await Self.store(keeping: folder)

        #expect(next.machines.map(\.name) == ["This Mac"])
        #expect(next.machines.first?.hostKey == question.shown)

        // Nothing keeps the connection yet: it is ended again.
        #expect(await eventually { sshd.log.contains("Connection closed by 127.0.0.1") || sshd.log.contains("disconnected by user") || sshd.log.contains("Received disconnect from 127.0.0.1") })
    }

    @Test func aMachineThatShowsAnotherHostKeyIsAskedForNoLogin() async throws {
        let other = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILvsbI8wVdYlJ61B/r+UMP0QGzUz6A948qMiQ0NN7frv"

        let id = Machine.ID(rawValue: UUID().uuidString)
        let record = MachineRecord(id: id, name: "This Mac", host: "127.0.0.1", port: sshd.port, user: sshd.user, system: .mac)

        // A phone that trusted another key for the machine's place before.
        let files = KeptFolder(folder: folder)

        try files.write(try KeptFormat.bytes(of: MachinesFile([record])), to: .machines)
        try files.write(try KeptFormat.bytes(of: KnownHostsFile([KnownHost(host: "127.0.0.1", port: sshd.port, key: other)])), to: .knownHosts)

        let store = await Self.store(keeping: folder)
        let machine = try #require(store.machine(id))

        try sshd.authorize([try #require(Self.keyLine(of: store))])

        #expect(await eventually { machine.standing != .connecting(.reaching) })
        #expect(machine.standing == .troubled(Trouble(.hostKeyChanged)))
        #expect(machine.changedHostKey == HostKey(kind: "ED25519", fingerprint: sshd.fingerprint))
        #expect(machine.hostKey == HostKey(kind: "ED25519", fingerprint: SSHHostKey(line: other)!.fingerprint))
        #expect(machine.hostKeyQuestion == nil)
        #expect(!sshd.log.contains("userauth-request"))
        #expect(!sshd.log.contains("Accepted publickey"))

        // Trying again changes nothing, and nothing trusts the other key.
        store.tryAgain(id)

        #expect(await eventually { machine.standing == .troubled(Trouble(.hostKeyChanged)) })
        #expect(!sshd.log.contains("Accepted publickey"))
    }

    @Test func aPortNothingListensOnIsSaidSo() async throws {
        let id = try #require(store.addAndSave(draft(port: try TestSSHD.freePort())))
        let machine = try #require(store.machine(id))

        // It is tried again by itself, after a wait.
        #expect(await eventually { machine.standing == .troubled(Trouble(.nothingListens, isTriedAgain: true)) })
    }

    @Test func aNameNobodyKnowsIsSaidSo() async throws {
        var draft = draft()

        draft.host = "no-such-machine.invalid"

        let id = try #require(store.addAndSave(draft))
        let machine = try #require(store.machine(id))

        #expect(await eventually { machine.standing == .troubled(Trouble(.unknownName, isTriedAgain: true)) })
    }

    @Test func aNewKeyOfThePhonesIsRefusedUntilItsLineIsThere() async throws {
        let id = try #require(store.addAndSave(draft()))
        let machine = try #require(store.machine(id))
        let first = try #require(keyLine)

        try sshd.authorize([first])

        #expect(await eventually { machine.hostKeyQuestion != nil })

        store.trust(try #require(machine.hostKeyQuestion))

        #expect(await eventually { machine.standing == .loggedInWithoutZutto })

        store.makeNewPhoneKey()
        await store.whenTheKeychainIsQuiet()

        let second = try #require(keyLine)

        #expect(second != first)
        #expect(await eventually { machine.standing == .troubled(Trouble(.loginRefused)) })

        try sshd.authorize([second])
        store.tryAgain(id)

        #expect(await eventually { machine.standing == .loggedInWithoutZutto })
    }

    @Test func twoUsersOfOneMachineShareTheHostKey() async throws {
        var other = draft("As somebody else")

        other.user = "zutto-nobody"

        // The same machine for the same user is in the list once.
        let one = try #require(store.addAndSave(draft("One")))

        #expect(store.addAndSave(draft("Two")) == nil)
        #expect(store.problems(in: draft("Two")) == [.host: .alreadyListed])

        let two = try #require(store.addAndSave(other))
        let first = try #require(store.machine(one))
        let second = try #require(store.machine(two))

        try sshd.authorize([try #require(keyLine)])

        #expect(await eventually { first.hostKeyQuestion != nil && second.hostKeyQuestion != nil })

        // One answer is enough for both: the other user is refused, and no longer asked about the key.
        store.trust(try #require(first.hostKeyQuestion))

        #expect(await eventually { first.standing == .loggedInWithoutZutto && second.standing == .troubled(Trouble(.loginRefused)) })
        #expect(second.hostKey == first.hostKey)
        #expect(second.hostKeyQuestion == nil)

        // The key stays while the other machine is listed, and goes with the last.
        store.remove(one)

        #expect(second.hostKey != nil)
        #expect(store.state.machines.hosts.count == 1)

        store.remove(two)

        #expect(store.state.machines.hosts.isEmpty)
        #expect(store.machines.isEmpty)
    }
}
#endif
