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
        (.unreadableEntry(position: 3, reason: "has no name"), "machine 3, which has no name"),
        (.badDestination(machine: "Attic", .empty), #"the machine "Attic", whose destination is empty"#),
        (.badDestination(machine: "Attic", .startsWithDash), #"the machine "Attic", whose destination starts with "-" and would be an option to ssh"#),
        (.badDestination(machine: "Attic", .hasWhitespace), #"the machine "Attic", whose destination has a blank or a control character in it"#),
        (.duplicateName("Attic"), #"a second machine named "Attic""#),
    ])
    func problemSaysWhatWasLeftOut(problem: RemoteMachineProblem, message: String) {
        #expect(problem.message == message)
    }
}
