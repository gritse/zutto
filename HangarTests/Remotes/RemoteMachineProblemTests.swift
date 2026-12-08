//
//  RemoteMachineProblemTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

/// How what was left out of `remotes.json` is worded for the log, after "Ignored in
/// remotes.json:".
struct RemoteMachineProblemTests {
    @Test(arguments: [
        (RemoteMachineProblem.unknownField("version", position: nil), #"the field "version" at the top of the file, which Hangar does not know"#),
        (.unknownField("enable", position: 2), #"the field "enable" of machine 2, which Hangar does not know"#),
        (.unknownField("en\nabled\u{1B}[0m\u{202E}", position: 2), #"the field "en\u{A}abled\u{1B}[0m\u{202E}" of machine 2, which Hangar does not know"#),
        (.unknownField(String(repeating: "x", count: 41), position: nil), "the field \"\(String(repeating: "x", count: 40))…\" at the top of the file, which Hangar does not know"),
        (.unknownField(String(repeating: "x", count: 40), position: nil), "the field \"\(String(repeating: "x", count: 40))\" at the top of the file, which Hangar does not know"),
        (.unreadableEntry(position: 3, reason: .notAnObject), "machine 3, which is not an object"),
        (.unreadableEntry(position: 3, reason: .noName), "machine 3, which has no name"),
        (.unreadableEntry(position: 3, reason: .nameNotText), "machine 3, which has a name that is not text"),
        (.unreadableEntry(position: 3, reason: .noDestination), "machine 3, which has no destination"),
        (.unreadableEntry(position: 3, reason: .destinationNotText), "machine 3, which has a destination that is not text"),
        (.unreadableEntry(position: 3, reason: .enabledNotBool), #"machine 3, which has an "enabled" that is neither true nor false"#),
        (.unreadableEntry(position: 3, reason: .emptyName), "machine 3, which has an empty name"),
        (.unreadableEntry(position: 3, reason: .kindNotText), #"machine 3, which has a "kind" that is not text"#),
        (.unreadableEntry(position: 3, reason: .unknownKind("win\ndows")), #"machine 3, whose "kind" "win\u{A}dows" is neither "mac" nor "linux""#),
        (.unreadableEntry(position: 3, reason: .badCharacterInName), "machine 3, which has a line break or a control character in its name"),
        (.badDestination(machine: "Attic", .empty), #"the machine "Attic", whose destination is empty"#),
        (.badDestination(machine: "Attic", .startsWithDash), #"the machine "Attic", whose destination starts with "-" and would be an option to ssh"#),
        (.badDestination(machine: "Attic", .hasBlankOrControlCharacter), #"the machine "Attic", whose destination has a blank or a control character in it"#),
        (.duplicateName("Attic"), #"a second machine named "Attic""#),
    ])
    func problemSaysWhatWasLeftOut(problem: RemoteMachineProblem, message: String) {
        #expect(problem.message == message)
    }
}
