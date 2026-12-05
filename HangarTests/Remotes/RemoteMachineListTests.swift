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

    @Test func blanksAroundANameAndADestinationAreDropped() throws {
        let list = try read(#"{ "machines": [{ "name": " Playground ", "destination": " playground\n" }] }"#)

        #expect(list == RemoteMachineList(machines: [.sample(name: "Playground", destination: "playground")]))
    }

    @Test func machineMayBeNamedAsTheLocalOneIsCalled() throws {
        let list = try read(#"{ "machines": [{ "name": "This Mac", "destination": "mini" }] }"#)

        #expect(list == RemoteMachineList(machines: [.sample(name: "This Mac", destination: "mini")]))
    }

    // MARK: No machines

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
            .unreadableEntry(position: 1, reason: "has no name"),
        ]))
    }

    // MARK: Entries that are no machines

    @Test(arguments: [
        (#""playground""#, "is not an object"),
        ("7", "is not an object"),
        ("null", "is not an object"),
        (#"["Playground", "playground"]"#, "is not an object"),
        (#"{ "destination": "playground" }"#, "has no name"),
        (#"{ "name": 7, "destination": "playground" }"#, "has a name that is not text"),
        (#"{ "name": null, "destination": "playground" }"#, "has a name that is not text"),
        (#"{ "name": "Playground" }"#, "has no destination"),
        (#"{ "name": "Playground", "destination": ["playground"] }"#, "has a destination that is not text"),
        (#"{ "name": "Playground", "destination": "playground", "enabled": "no" }"#, "has an \"enabled\" that is neither true nor false"),
        (#"{ "name": "Playground", "destination": "playground", "enabled": 0 }"#, "has an \"enabled\" that is neither true nor false"),
        (#"{ "name": "Playground", "destination": "playground", "enabled": null }"#, "has an \"enabled\" that is neither true nor false"),
        (#"{ "name": "", "destination": "playground" }"#, "has an empty name"),
        (#"{ "name": "  ", "destination": "playground" }"#, "has an empty name"),
        (#"{ "name": "Play\nground", "destination": "playground" }"#, "has a control character in its name"),
        (#"{ "name": "Play\u001bground", "destination": "playground" }"#, "has a control character in its name"),
    ])
    func entryThatIsNoMachineIsLeftOutAndTheOthersAreRead(entry: String, reason: String) throws {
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
        ("host -p 22", .hasWhitespace),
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
