//
//  ClaudeAgentsOutputTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit

/// Reading the list of sessions that `claude agents --json` prints.
struct ClaudeAgentsOutputTests {
    /// Two sessions in terminals and one in the background, as Claude Code 2.1.330
    /// prints them.
    private static let output = Data("""
    [
      {"pid": 18360, "cwd": "/Users/me/src", "kind": "interactive", "startedAt": 1795794000000,
       "sessionId": "b7300cd9-e472-49ee-bd42-1f06a7111317", "name": "fix the build", "status": "idle"},
      {"pid": 51348, "cwd": "/tmp", "kind": "interactive", "startedAt": 1795794100000,
       "sessionId": "f0fea11f-eece-4685-973c-0e069bb8134f", "status": "busy"},
      {"id": "job-1", "cwd": "/tmp", "kind": "background", "startedAt": 1795794200000, "state": "done"}
    ]
    """.utf8)

    @Test func sessionOfAProcessIsTheOneListedForIt() throws {
        #expect(try ClaudeAgentsOutput.sessionID(ofProcess: 51348, in: Self.output) == "f0fea11f-eece-4685-973c-0e069bb8134f")
    }

    @Test func processThatIsNotListedHasNoSession() throws {
        #expect(try ClaudeAgentsOutput.sessionID(ofProcess: 99, in: Self.output) == nil)
    }

    /// A session shows up in the list before it has an id.
    @Test func processListedWithoutASessionHasNone() throws {
        let output = Data(#"[{"pid": 7, "cwd": "/tmp", "kind": "interactive", "startedAt": 1}]"#.utf8)

        #expect(try ClaudeAgentsOutput.sessionID(ofProcess: 7, in: output) == nil)
    }

    @Test func emptyListHasNoSession() throws {
        #expect(try ClaudeAgentsOutput.sessionID(ofProcess: 7, in: Data("[]".utf8)) == nil)
    }

    @Test(arguments: ["", "not json", #"{"pid": 7}"#, "Unknown command: agents"])
    func whatIsNotAListOfSessionsIsUnreadable(text: String) {
        #expect(throws: ClaudeSessionError.unreadable) {
            try ClaudeAgentsOutput.sessionID(ofProcess: 7, in: Data(text.utf8))
        }
    }

    // MARK: Every running session

    @Test func runningSessionsAreTheOnesInTerminalsWithWhatClaudeCodeSaysAboutThem() throws {
        let sessions = try ClaudeAgentsOutput.runningSessions(in: Self.output)

        #expect(sessions == [
            RunningClaudeSession(
                id: "b7300cd9-e472-49ee-bd42-1f06a7111317",
                pid: 18360,
                folder: "/Users/me/src",
                name: "fix the build",
                isBusy: false,
                startedAt: Date(timeIntervalSince1970: 1_795_794_000)
            ),
            RunningClaudeSession(
                id: "f0fea11f-eece-4685-973c-0e069bb8134f",
                pid: 51348,
                folder: "/tmp",
                name: nil,
                isBusy: true,
                startedAt: Date(timeIntervalSince1970: 1_795_794_100)
            ),
        ])
    }

    @Test func sessionWithoutAnIdAProcessOrAFolderIsLeftOut() throws {
        let output = Data("""
        [
          {"pid": 7, "cwd": "/tmp", "kind": "interactive", "startedAt": 1},
          {"cwd": "/tmp", "kind": "interactive", "sessionId": "b7300cd9-e472-49ee-bd42-1f06a7111317"},
          {"pid": 8, "kind": "interactive", "sessionId": "b7300cd9-e472-49ee-bd42-1f06a7111317"}
        ]
        """.utf8)

        #expect(try ClaudeAgentsOutput.runningSessions(in: output).isEmpty)
    }

    @Test func unknownFieldsAndAnUnknownStatusChangeNothing() throws {
        let output = Data("""
        [{"pid": 7, "cwd": "/tmp", "kind": "interactive", "startedAt": 2000, "sessionId": "abc",
          "status": "pondering", "model": "opus", "tokens": {"in": 1}}]
        """.utf8)

        let sessions = try ClaudeAgentsOutput.runningSessions(in: output)

        #expect(sessions.map(\.isBusy) == [false])
        #expect(sessions.map(\.startedAt) == [Date(timeIntervalSince1970: 2)])
    }

    @Test func fieldInAnotherFormIsMissingAndBreaksNeitherQuestion() throws {
        let output = Data("""
        [{"pid": 7, "cwd": "/tmp", "kind": "interactive", "startedAt": "2026-11-30T18:00:00Z",
          "sessionId": "b7300cd9-e472-49ee-bd42-1f06a7111317", "name": 12, "status": {"is": "busy"}}]
        """.utf8)

        #expect(try ClaudeAgentsOutput.sessionID(ofProcess: 7, in: output) == "b7300cd9-e472-49ee-bd42-1f06a7111317")

        let sessions = try ClaudeAgentsOutput.runningSessions(in: output)

        #expect(sessions.map(\.id) == ["b7300cd9-e472-49ee-bd42-1f06a7111317"])
        #expect(sessions.map(\.name) == [nil])
        #expect(sessions.map(\.isBusy) == [false])
    }

    @Test func listThatCannotBeReadHasNoRunningSessionsToGive() {
        #expect(throws: ClaudeSessionError.unreadable) {
            try ClaudeAgentsOutput.runningSessions(in: Data("Unknown command: agents".utf8))
        }
    }

    // MARK: How a session reads in a list

    @Test func sessionIsCalledByItsNameOrElseByItsFolder() {
        #expect(RunningClaudeSession.sample(1, name: "fix the build").title == "fix the build")
        #expect(RunningClaudeSession.sample(1, folder: "/Users/me/src/hangar").title == "hangar")
    }

    @Test func folderOfASessionIsShownWithATildeForHome() {
        #expect(RunningClaudeSession.sample(1, folder: NSHomeDirectory() + "/src").folderLabel == "~/src")
        #expect(RunningClaudeSession.sample(1, folder: "/tmp").folderLabel == "/tmp")
    }
}
