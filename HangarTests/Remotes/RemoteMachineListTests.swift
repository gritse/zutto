//
//  RemoteMachineListTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

/// What reading the content of `remotes.json` gives: the machines, what was left out,
/// and when nothing can be read at all.
struct RemoteMachineListTests {
    private func read(_ json: String) throws(RemoteMachinesError) -> RemoteMachineList {
        try RemoteMachineList(json: Data(json.utf8))
    }

    /// The reason the content is refused for, or `nil` when it is read.
    private func reasonItIsUnreadable(_ json: String) -> String? {
        do {
            _ = try read(json)

            return nil
        } catch .unreadable(let reason) {
            return reason
        } catch {
            return nil
        }
    }

    // MARK: Machines

    @Test func machinesAreReadInTheOrderTheyAreWritten() throws {
        let list = try read(
            """
            {
              "machines": [
                { "name": "Playground", "destination": "playground" },
                { "name": "Build box", "destination": "ci@build.example.com", "enabled": false },
                { "name": "Attic", "destination": "ssh://me@attic:2222", "enabled": true }
              ]
            }
            """
        )

        #expect(list == RemoteMachineList(machines: [
            .sample(name: "Playground", destination: "playground"),
            .sample(name: "Build box", destination: "ci@build.example.com", isEnabled: false),
            .sample(name: "Attic", destination: "ssh://me@attic:2222"),
        ]))
    }

    @Test func machineThatDoesNotSayIsInUse() throws {
        let list = try read(#"{ "machines": [{ "name": "Playground", "destination": "playground" }] }"#)

        #expect(list.machines.map(\.isEnabled) == [true])
    }

    @Test func machineThatDoesNotSayItsKindIsOfTheModelForLinux() throws {
        let list = try read(#"{ "machines": [{ "name": "Playground", "destination": "playground" }] }"#)

        #expect(list.machines.map(\.kind) == [.linux])
    }

    @Test func kindSaysWhetherAMachineIsAMac() throws {
        let list = try read(
            """
            { "machines": [
              { "name": "Work", "destination": "work-mac", "kind": "mac" },
              { "name": "Playground", "destination": "playground", "kind": "linux" }
            ] }
            """
        )

        #expect(list == RemoteMachineList(machines: [.sampleMac(), .sample()], problems: []))
    }

    @Test func blanksAroundANameAndADestinationAreDropped() throws {
        let list = try read(#"{ "machines": [{ "name": " Playground ", "destination": " playground\n" }] }"#)

        #expect(list == RemoteMachineList(machines: [.sample(name: "Playground", destination: "playground")]))
    }

    @Test func machineMayBeNamedAsTheLocalOneIsCalled() throws {
        let list = try read(#"{ "machines": [{ "name": "This Mac", "destination": "mini" }] }"#)

        #expect(list == RemoteMachineList(machines: [.sample(name: "This Mac", destination: "mini")]))
    }

    /// The character that joins the people of a family into one emoji shows nothing
    /// by itself, and is no reason to refuse a name.
    @Test func nameMayHaveAnEmojiMadeOfSeveralInIt() throws {
        let list = try read(#"{ "machines": [{ "name": "Home \ud83d\udc68\u200d\ud83d\udc69\u200d\ud83d\udc67", "destination": "home" }] }"#)

        #expect(list == RemoteMachineList(machines: [.sample(name: "Home \u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}", destination: "home")]))
    }

    @Test func contentBehindAByteOrderMarkIsRead() throws {
        let json = Data([0xEF, 0xBB, 0xBF]) + Data(#"{ "machines": [{ "name": "Playground", "destination": "playground" }] }"#.utf8)

        #expect(try RemoteMachineList(json: json) == RemoteMachineList(machines: [.sample()]))
    }

    /// Foundation reads the first of two fields with one name, and says nothing.
    @Test func ofAFieldWrittenTwiceTheFirstIsRead() throws {
        let list = try read(#"{ "machines": [{ "name": "Playground", "destination": "first", "destination": "second" }] }"#)

        #expect(list == RemoteMachineList(machines: [.sample(name: "Playground", destination: "first")]))
    }

    // MARK: No machines

    @Test func byteOrderMarkWithNothingBehindItGivesNoMachinesAndNoProblem() throws {
        #expect(try RemoteMachineList(json: Data([0xEF, 0xBB, 0xBF])) == RemoteMachineList())
        #expect(try RemoteMachineList(json: Data([0xEF, 0xBB, 0xBF]) + Data(" \n".utf8)) == RemoteMachineList())
    }

    @Test(arguments: ["", " \n\t\r\n", "{}", #"{ "machines": [] }"#])
    func contentThatListsNothingGivesNoMachinesAndNoProblem(json: String) throws {
        #expect(try read(json) == RemoteMachineList())
    }

    // MARK: Content that cannot be read

    @Test(arguments: [
        "machines",
        #"{ "machines": [{ "name": "Playground", "destination": "playground" }"#,
        #"{ "machines": [] } // mine"#,
        #"[{ "name": "Playground", "destination": "playground" }]"#,
        #""playground""#,
        #"{ "machines": { "name": "Playground", "destination": "playground" } }"#,
        #"{ "machines": "playground" }"#,
        #"{ "machines": null }"#,
    ])
    func contentThatIsNoListOfMachinesIsRefusedWhole(json: String) {
        #expect(reasonItIsUnreadable(json) != nil)
    }

    @Test func contentThatIsNotJSONSaysWhereItStops() {
        let reason = reasonItIsUnreadable(
            """
            {
              "machines": [
                { "name": "Playground", "destination": "playground" }
                // the one in the attic
              ]
            }
            """
        )

        #expect(reason?.contains("line 4") == true)
    }

    /// Foundation reads a comma after the last entry, though JSON has none there.
    @Test func commaAfterTheLastMachineIsTaken() throws {
        let list = try read(#"{ "machines": [{ "name": "Playground", "destination": "playground" },], }"#)

        #expect(list == RemoteMachineList(machines: [.sample(name: "Playground", destination: "playground")]))
    }

    @Test func listThatIsNoListSaysWhichFieldItIs() {
        let reason = reasonItIsUnreadable(#"{ "machines": "playground" }"#)

        #expect(reason?.contains("\"machines\"") == true)
    }

    // MARK: Fields Hangar does not know

    @Test func unknownFieldsAreToldAndTheRestIsRead() throws {
        let list = try read(
            """
            {
              "version": 2,
              "machines": [
                { "name": "Playground", "destination": "playground", "enable": false, "color": "red" }
              ],
              "comment": "mine"
            }
            """
        )

        #expect(list == RemoteMachineList(
            machines: [.sample(name: "Playground", destination: "playground")],
            problems: [
                .unknownField("comment", position: nil),
                .unknownField("version", position: nil),
                .unknownField("color", position: 1),
                .unknownField("enable", position: 1),
            ]
        ))
    }

    @Test func unknownFieldOfAnEntryThatIsLeftOutIsToldToo() throws {
        let list = try read(#"{ "machines": [{ "nme": "Playground", "destination": "playground" }] }"#)

        #expect(list == RemoteMachineList(problems: [
            .unknownField("nme", position: 1),
            .unreadableEntry(position: 1, reason: .noName),
        ]))
    }

    // MARK: Entries that are no machines

    @Test(arguments: [
        (#""playground""#, RemoteMachineEntry.Rejection.notAnObject),
        ("7", .notAnObject),
        ("null", .notAnObject),
        (#"["Playground", "playground"]"#, .notAnObject),
        (#"{ "destination": "playground" }"#, .noName),
        (#"{ "name": 7, "destination": "playground" }"#, .nameNotText),
        (#"{ "name": null, "destination": "playground" }"#, .nameNotText),
        (#"{ "name": "Playground" }"#, .noDestination),
        (#"{ "name": "Playground", "destination": ["playground"] }"#, .destinationNotText),
        (#"{ "name": "Playground", "destination": "playground", "enabled": "no" }"#, .enabledNotBool),
        (#"{ "name": "Playground", "destination": "playground", "enabled": 0 }"#, .enabledNotBool),
        (#"{ "name": "Playground", "destination": "playground", "enabled": null }"#, .enabledNotBool),
        (#"{ "name": "Playground", "destination": "playground", "kind": 1 }"#, .kindNotText),
        (#"{ "name": "Playground", "destination": "playground", "kind": "Mac" }"#, .unknownKind("Mac")),
        (#"{ "name": "Playground", "destination": "playground", "kind": "windows" }"#, .unknownKind("windows")),
        (#"{ "name": "", "destination": "playground" }"#, .emptyName),
        (#"{ "name": "  ", "destination": "playground" }"#, .emptyName),
        (#"{ "name": "\u2060", "destination": "playground" }"#, .emptyName),
        (#"{ "name": " \ufeff\u2060 ", "destination": "playground" }"#, .emptyName),
        (#"{ "name": "\ufe0f", "destination": "playground" }"#, .emptyName),
        (#"{ "name": "\u3164", "destination": "playground" }"#, .emptyName),
        (#"{ "name": "\u115f\u1160\uffa0", "destination": "playground" }"#, .emptyName),
        (#"{ "name": "\u200e \u3164\ufe0f\u2060", "destination": "playground" }"#, .emptyName),
        (#"{ "name": "Play\nground", "destination": "playground" }"#, .badCharacterInName),
        (#"{ "name": "Play\u001bground", "destination": "playground" }"#, .badCharacterInName),
        (#"{ "name": "Play\u2028ground", "destination": "playground" }"#, .badCharacterInName),
        (#"{ "name": "Play\u2029ground", "destination": "playground" }"#, .badCharacterInName),
    ])
    func entryThatIsNoMachineIsLeftOutAndTheOthersAreRead(entry: String, reason: RemoteMachineEntry.Rejection) throws {
        let list = try read(
            """
            { "machines": [
              { "name": "Attic", "destination": "attic" },
              \(entry),
              { "name": "Build box", "destination": "build" }
            ] }
            """
        )

        #expect(list == RemoteMachineList(
            machines: [.sample(name: "Attic", destination: "attic"), .sample(name: "Build box", destination: "build")],
            problems: [.unreadableEntry(position: 2, reason: reason)]
        ))
    }

    @Test(arguments: [
        ("", RemoteDestination.Rejection.empty),
        ("-oProxyCommand=x", .startsWithDash),
        ("host -p 22", .hasBlankOrControlCharacter),
    ])
    func machineWhoseDestinationIsRefusedIsLeftOut(destination: String, rejection: RemoteDestination.Rejection) throws {
        let list = try read(
            """
            { "machines": [
              { "name": "Attic", "destination": "\(destination)" },
              { "name": "Build box", "destination": "build" }
            ] }
            """
        )

        #expect(list == RemoteMachineList(
            machines: [.sample(name: "Build box", destination: "build")],
            problems: [.badDestination(machine: "Attic", rejection)]
        ))
    }

    // MARK: Two machines with one name

    @Test func ofTwoMachinesWithOneNameTheFirstIsKept() throws {
        let list = try read(
            """
            { "machines": [
              { "name": "Playground", "destination": "first" },
              { "name": "Build box", "destination": "build" },
              { "name": "Playground ", "destination": "second", "enabled": false }
            ] }
            """
        )

        #expect(list == RemoteMachineList(
            machines: [.sample(name: "Playground", destination: "first"), .sample(name: "Build box", destination: "build")],
            problems: [.duplicateName("Playground")]
        ))
    }

    /// A machine is known by its name, and the sidebar shows it: two names that look
    /// the same must not be two machines.
    @Test(arguments: [
        #"Playground\u2060"#,
        #"Playground\ufeff"#,
        #"\u200ePlayground"#,
        #"\u200e \u2060Playground\u200b \u2060"#,
    ])
    func nameThatDiffersByWhatShowsNothingAtItsEndsIsTheSameName(name: String) throws {
        let list = try read(
            """
            { "machines": [
              { "name": "Playground", "destination": "first" },
              { "name": "\(name)", "destination": "second" }
            ] }
            """
        )

        #expect(list == RemoteMachineList(
            machines: [.sample(name: "Playground", destination: "first")],
            problems: [.duplicateName("Playground")]
        ))
    }

    @Test func whatShowsNothingAtTheEndsOfANameIsDropped() throws {
        let list = try read(#"{ "machines": [{ "name": "\u200e Play\u200dground\u2060 ", "destination": "playground" }] }"#)

        #expect(list.machines.map(\.name) == ["Play\u{200D}ground"])
    }

    /// The flag of Scotland ends with a tag, which is of the kind that shows nothing
    /// and is part of the flag.
    @Test func nameMayEndWithAFlagThatIsSpelledWithTags() throws {
        let flag = "\u{1F3F4}\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}"
        let list = try read(#"{ "machines": [{ "name": "Attic \#(flag)", "destination": "attic" }] }"#)

        #expect(list.machines.map(\.name) == ["Attic " + flag])
    }

    /// A cloud drawn as an emoji is a cloud and the character that asks for the
    /// emoji, which is no reason to change the name.
    @Test func nameMayEndWithACharacterThatChoosesAForm() throws {
        let list = try read(#"{ "machines": [{ "name": "\u2601\ufe0f", "destination": "cloud" }] }"#)

        #expect(list.machines.map(\.name) == ["\u{2601}\u{FE0F}"])
    }

    @Test func namesThatDifferInCaseAreTwoMachines() throws {
        let list = try read(
            """
            { "machines": [
              { "name": "Playground", "destination": "first" },
              { "name": "playground", "destination": "second" }
            ] }
            """
        )

        #expect(list.machines.map(\.name) == ["Playground", "playground"])
        #expect(list.problems.isEmpty)
    }

    @Test func nameOfAMachineThatWasLeftOutIsStillFree() throws {
        let list = try read(
            """
            { "machines": [
              { "name": "Playground", "destination": "-oProxyCommand=x" },
              { "name": "Playground", "destination": "playground" }
            ] }
            """
        )

        #expect(list == RemoteMachineList(
            machines: [.sample(name: "Playground", destination: "playground")],
            problems: [.badDestination(machine: "Playground", .startsWithDash)]
        ))
    }
}
