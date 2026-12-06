//
//  ClaudeAgentsListingTests.swift
//  HangarTests
//

import Foundation
import Testing
@testable import HangarKit
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// Whether a session can be resumed, read from the files Claude Code keeps. These tests
/// build such files in a temporary folder. Claude Code is never run.
@MainActor
struct ClaudeAgentsListingTests {
    private static let id = "b7300cd9-e472-49ee-bd42-1f06a7111317"

    private let folder: TemporaryFolder
    private let listing: ClaudeAgentsListing

    init() throws {
        folder = try TemporaryFolder()
        listing = ClaudeAgentsListing(defaultConfigFolder: folder.url)
    }

    /// Writes a transcript for the session into a project folder of the config folder.
    private func writeTranscript(of id: String, project: String, in configFolder: URL) throws {
        let project = configFolder.appending(path: "projects").appending(path: project)

        try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
        try Data("{}\n".utf8).write(to: project.appending(path: "\(id).jsonl"))
    }

    @Test func sessionWithATranscriptCanBeResumed() async throws {
        try writeTranscript(of: "another-session", project: "-Users-me-first", in: folder.url)
        try writeTranscript(of: Self.id, project: "-Users-me-second", in: folder.url)

        #expect((await listing.canResume(ClaudeSession(id: Self.id))))
    }

    /// A session that never got a prompt.
    @Test func sessionWithoutATranscriptCannotBeResumed() async throws {
        try writeTranscript(of: "another-session", project: "-Users-me-first", in: folder.url)

        #expect(!(await listing.canResume(ClaudeSession(id: Self.id))))
    }

    /// Claude Code may keep its conversations elsewhere one day. Then nothing can be
    /// told, and it is left to Claude Code to say whether it finds the session.
    @Test func sessionCanBeResumedWhenThereIsNoFolderOfConversations() async {
        #expect((await listing.canResume(ClaudeSession(id: Self.id))))
    }

    @Test func transcriptIsLookedForInTheConfigFolderOfTheSession() async throws {
        let elsewhere = try TemporaryFolder()

        try writeTranscript(of: Self.id, project: "-Users-me-work", in: elsewhere.url)
        try writeTranscript(of: "another-session", project: "-Users-me-first", in: folder.url)

        #expect((await listing.canResume(ClaudeSession(id: Self.id, configFolder: elsewhere.url.path))))
        #expect(!(await listing.canResume(ClaudeSession(id: Self.id))))
    }

    @Test func transcriptInTheUsualFolderDoesNotCountForASessionKeptElsewhere() async throws {
        let elsewhere = try TemporaryFolder()

        try writeTranscript(of: Self.id, project: "-Users-me-first", in: folder.url)
        try writeTranscript(of: "another-session", project: "-Users-me-work", in: elsewhere.url)

        #expect(!(await listing.canResume(ClaudeSession(id: Self.id, configFolder: elsewhere.url.path))))
    }
}
