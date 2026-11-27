//
//  ClaudeAgentsOutputTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import Hangar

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
}
