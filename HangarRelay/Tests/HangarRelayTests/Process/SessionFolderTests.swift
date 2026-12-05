//
//  SessionFolderTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Where the socket of a session is that is asked for by a name, and what a name is.
struct SessionFolderTests {
    // MARK: The folder

    @Test func usualFolderIsAnAbsolutePathThatLeavesRoomForAName() {
        let longest = SessionFolder.socket(named: String(repeating: "s", count: 36), in: SessionFolder.usual)

        #expect(SessionFolder.usual.hasPrefix("/"))
        #expect(longest.utf8.count <= SessionSocket.maxPathLength, "\(longest) is \(longest.utf8.count) bytes long")
    }

    @Test func folderIsTheUsualOneWhenNothingSaysOtherwise() {
        #expect(SessionFolder.current(in: [:]) == SessionFolder.usual)
        #expect(SessionFolder.current(in: ["HOME": "/home/me"]) == SessionFolder.usual)
        #expect(SessionFolder.current(in: ["HANGAR_SESSION_FOLDER": ""]) == SessionFolder.usual)
    }

    @Test func variableNamesAnotherFolder() {
        #expect(SessionFolder.variable == "HANGAR_SESSION_FOLDER")
        #expect(SessionFolder.current(in: ["HANGAR_SESSION_FOLDER": "/tmp/try"]) == "/tmp/try")
    }

    /// A session changes to the root folder, where a path that is not absolute
    /// would name another place than where it was started: there is no folder then.
    @Test(arguments: ["try", "./try", "~/try", " /tmp/try"])
    func folderNamedByAPathThatIsNotAbsoluteIsNoFolder(named: String) {
        #expect(SessionFolder.current(in: ["HANGAR_SESSION_FOLDER": named]) == nil)
    }

    @Test func socketIsNamedInsideTheFolder() {
        #expect(SessionFolder.socket(named: "a1", in: "/tmp/hangar-501") == "/tmp/hangar-501/a1")
        #expect(SessionFolder.socket(named: "a1", in: "/tmp/hangar-501/") == "/tmp/hangar-501/a1")
    }

    // MARK: A name

    @Test(arguments: [
        "a",
        "a1",
        "8F3A1C02-77E4-4B19-9C55-0D2E6A7B8C91",
        "work_tab.2",
        "-",
        "a.",
        String(repeating: "s", count: 64),
    ])
    func wordOfLettersDigitsDotsDashesAndUnderscoresIsAName(word: String) {
        #expect(SessionFolder.isName(word))
    }

    /// What is no name: nothing, more than 64 bytes, a dot at the start, where the
    /// name of a socket that does not listen yet begins, and whatever a shell or a
    /// path would read as something else.
    @Test(arguments: [
        "",
        String(repeating: "s", count: 65),
        ".",
        "..",
        ".a1",
        "a/b",
        "/a",
        "a b",
        "a;b",
        "a$b",
        "a'b",
        "séance",
        "a\n",
    ])
    func anythingElseIsNoName(word: String) {
        #expect(!SessionFolder.isName(word))
    }
}
