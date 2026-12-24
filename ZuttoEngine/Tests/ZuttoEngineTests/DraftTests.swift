//
//  DraftTests.swift
//  ZuttoEngineTests
//

import Testing
@testable import ZuttoEngine

/// What a form's fields may hold, as a table.
struct DraftTests {
    private typealias Problems = [MachineDraft.Field: MachineDraft.Problem]

    private static let others = [MachineRecord.sample(1, name: "Workshop"), .sample(2, name: "Attic", host: "elsewhere.example")]

    @Test func aFreshFormMissesEverythingButThePort() {
        #expect(MachineDraft().problems(among: []) == [.name: .missing, .host: .missing, .user: .missing])
    }

    @Test func aFilledFormHasNoProblem() {
        #expect(MachineDraft.sample("Cellar", host: "cellar.example").problems(among: Self.others).isEmpty)
    }

    @Test(arguments: [
        ("workshop.example", nil),
        ("workshop", nil),
        ("Workshop.local.", nil),
        ("my_box-2.lan", nil),
        ("zażółć.example", nil),
        ("192.168.1.20", nil),
        ("::1", nil),
        ("fd00::2", nil),
        ("fe80::1%en0", nil),
        ("::ffff:192.168.1.20", nil),
        ("  workshop.example  ", nil),
        ("fd00:0:0:0:0:0:0:2", nil),
        ("FE80::1%en0", nil),
        (String(repeating: "a", count: 63) + ".example", nil),
        ("work-shop.example", nil),
        ("", MachineDraft.Problem.missing),
        ("   ", .missing),
        ("work shop", .notAHost),
        ("me@workshop.example", .notAHost),
        ("ssh://workshop.example", .notAHost),
        ("workshop.example/", .notAHost),
        ("workshop..example", .notAHost),
        (".workshop", .notAHost),
        ("-workshop", .notAHost),
        ("workshop.example:22", .notAHost),
        ("192.168.1.20:2222", .notAHost),
        ("cafe:22", .notAHost),
        (":", .notAHost),
        ("::1::2", .notAHost),
        ("fd00::g", .notAHost),
        ("ｗｏｒｋｓｈｏｐ", .notAHost),
        ("workshop²³", .notAHost),
        ("workshop٢", .notAHost),
        (String(repeating: "a", count: 64), .notAHost),
        ("workshop-", .notAHost),
        ("workshop-.example", .notAHost),
        ("[::1]", .notAHost),
        ("fe80::1%", .notAHost),
        ("fe80::1%en 0", .notAHost),
        (String(repeating: "a", count: 254), .notAHost),
    ] as [(String, MachineDraft.Problem?)])
    func aHostIsANameOrAnAddress(host: String, problem: MachineDraft.Problem?) {
        #expect(MachineDraft.sample("Cellar", host: host).problems(among: [])[.host] == problem)
    }

    @Test(arguments: [
        ("22", nil),
        ("1", nil),
        ("65535", nil),
        (" 2222 ", nil),
        ("", MachineDraft.Problem.missing),
        ("0", .notAPort),
        ("65536", .notAPort),
        ("22x", .notAPort),
        ("+22", .notAPort),
        ("-22", .notAPort),
        ("2 2", .notAPort),
        ("٢٢", .notAPort),
        ("2.2", .notAPort),
        ("000022", .notAPort),
    ] as [(String, MachineDraft.Problem?)])
    func aPortIsANumberInDigits(port: String, problem: MachineDraft.Problem?) {
        #expect(MachineDraft.sample("Cellar", port: port).problems(among: [])[.port] == problem)
    }

    @Test(arguments: [
        ("Cellar", nil),
        ("Work shop 🛠", nil),
        ("", MachineDraft.Problem.missing),
        (" \n", .missing),
        ("Workshop", .nameTaken),
        ("  workshop ", .nameTaken),
        ("ATTIC", .nameTaken),
    ] as [(String, MachineDraft.Problem?)])
    func aNameIsThereAndNoOtherMachines(name: String, problem: MachineDraft.Problem?) {
        #expect(MachineDraft.sample(name, host: "cellar.example").problems(among: Self.others)[.name] == problem)
    }

    @Test func aMachineMayKeepItsOwnName() {
        let draft = MachineDraft.sample("Workshop", host: "cellar.example")

        #expect(draft.problems(among: Self.others, editing: Bench.machineID(1)).isEmpty)
        #expect(draft.problems(among: Self.others, editing: Bench.machineID(2)) == [.name: .nameTaken])
    }

    @Test(arguments: [
        ("workshop.example", "22", "me", MachineDraft.Problem.alreadyListed),
        ("Workshop.EXAMPLE", " 22 ", " me ", .alreadyListed),
        ("workshop.example.", "22", "me", .alreadyListed),
        ("workshop.example", "22", "root", nil),
        ("workshop.example", "2222", "me", nil),
        ("attic.example", "22", "me", nil),
        ("workshop.example", "22", "Me", nil),
    ] as [(String, String, String, MachineDraft.Problem?)])
    func oneMachineIsListedOnce(host: String, port: String, user: String, problem: MachineDraft.Problem?) {
        let draft = MachineDraft.sample("Cellar", host: host, port: port, user: user)

        #expect(draft.problems(among: Self.others) == (problem.map { [.host: $0] } ?? [:]))

        // It is itself no other machine, and the one beside it still is.
        #expect(draft.problems(among: Self.others, editing: Bench.machineID(1)).isEmpty)
        #expect(draft.problems(among: Self.others, editing: Bench.machineID(2)) == (problem.map { [.host: $0] } ?? [:]))
    }

    @Test func anAddressIsOnePlaceInItsShortAndItsLongForm() {
        let others = [MachineRecord.sample(1, name: "Workshop", host: "fd00::2"), .sample(2, name: "Attic", host: "FE80:0:0:0:0:0:0:1%en0")]

        for host in ["fd00::2", "FD00::2", "fd00:0:0:0:0:0:0:2", "fd00:0000::0002", "fe80::1%en0"] {
            #expect(MachineDraft.sample("Cellar", host: host).problems(among: others) == [.host: .alreadyListed], "\(host)")
        }

        // Another zone is another interface, and so another place.
        #expect(MachineDraft.sample("Cellar", host: "fe80::1%en1").problems(among: others).isEmpty)
        #expect(MachineDraft.sample("Cellar", host: "fd00::3").problems(among: others).isEmpty)
        #expect(HostPlace(host: "Workshop.Example.", port: 22) == HostPlace(host: "workshop.example", port: 22))
        #expect(HostPlace(host: "workshop.example", port: 22) != HostPlace(host: "workshop.example", port: 2222))
    }

    @Test func aMachineListedAlreadyIsSaidOnlyOfAHostThatIsOne() {
        #expect(MachineDraft.sample("Cellar", port: "x").problems(among: Self.others) == [.port: .notAPort])
        #expect(MachineDraft.sample("Cellar", user: "").problems(among: Self.others) == [.user: .missing])
    }

    @Test func aUserIsThere() {
        #expect(MachineDraft.sample("Cellar", user: " ").problems(among: [])[.user] == .missing)
        #expect(MachineDraft.sample("Cellar", user: "zoë").problems(among: []).isEmpty)
    }

    @Test func everyProblemIsToldAtOnce() {
        let draft = MachineDraft.sample("attic", host: "a b", port: "x", user: "")

        #expect(draft.problems(among: Self.others) == [.name: .nameTaken, .host: .notAHost, .port: .notAPort, .user: .missing])
    }

    @Test func whatIsSavedHasNoBlanksAroundIt() {
        let draft = MachineDraft.sample("  Cellar ", host: " Cellar.Example ", port: " 2222 ", user: " me ", system: .mac)

        #expect(draft.record(id: Bench.machineID(3)) == MachineRecord(
            id: Bench.machineID(3), name: "Cellar", host: "Cellar.Example", port: 2222, user: "me", system: .mac
        ))
        #expect(MachineDraft.sample(port: "x").record(id: Bench.machineID(3)) == nil)
    }
}
