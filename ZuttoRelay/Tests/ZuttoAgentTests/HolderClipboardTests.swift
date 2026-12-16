//
//  HolderClipboardTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A program's clipboard read (OSC 52 with `?`) in a real holder: with no window the
/// holder refuses it with the empty reply, once, so that the program does not wait;
/// with a window the question reaches the window, and the window's answer reaches the
/// program once, the holder adding none of its own. The holder's shell is a script that
/// asks and keeps what it reads in a file.
@Suite(.serialized)
@MainActor
struct HolderClipboardTests {
    private static let question = "\u{1B}]52;c;?\u{07}"
    private static let emptyReply = "\u{1B}]52;c;\u{1B}\\"

    /// A shell that waits for `go` lines (none when `waits` is false), then asks for
    /// the clipboard and writes everything it reads into `answers`.
    private static func shell(waits: Bool, writingInto answers: String, in folder: TemporaryFolder) throws -> String {
        let path = folder.url.path + "/asker.sh"
        let wait = waits ? "head -c 1 > /dev/null\n" : ""
        let script = """
            #!/bin/sh
            stty raw -echo
            \(wait)printf '\\033]52;c;?\\007'
            exec /bin/cat > '\(answers)'
            """

        try Data(script.utf8).write(to: URL(fileURLWithPath: path))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)

        return path
    }

    private static func text(at path: String) -> String {
        FileManager.default.contents(atPath: path).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    @Test func readWithNoWindowIsRefusedOnce() async throws {
        let folder = try TemporaryFolder.short()
        let catalog = try TemporaryFolder()
        let answers = catalog.url.path + "/answers"
        let shell = try Self.shell(waits: false, writingInto: answers, in: catalog)

        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon(catalog: catalog.url.path, socket: folder.url.path + "/d", holderShell: shell)
            let peer = try await CatalogSessions.subscriber(of: daemon)
            let session = try await CatalogSessions.newSession(peer, in: folder, sandbox)

            await waitUntil(timeout: .seconds(20)) { !Self.text(at: answers).isEmpty }

            #expect(Self.text(at: answers) == Self.emptyReply)

            _ = await peer.ask(.close(id: 9, session: session.id))
        }
    }

    @Test func readWithAWindowIsTheWindowsToAnswer() async throws {
        let folder = try TemporaryFolder.short()
        let catalog = try TemporaryFolder()
        let answers = catalog.url.path + "/answers"
        let shell = try Self.shell(waits: true, writingInto: answers, in: catalog)
        let reply = "\u{1B}]52;c;aGk=\u{1B}\\"

        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon(catalog: catalog.url.path, socket: folder.url.path + "/d", holderShell: shell)
            let peer = try await CatalogSessions.subscriber(of: daemon)
            let session = try await CatalogSessions.newSession(peer, in: folder, sandbox)
            let window = HolderWindow(transport: try sandbox.transport(to: session.socket), hello: .current)
            let seen = SeenOutputs(window.outputs)

            window.attach()

            // The window is there once its paint came: the shell may ask now.
            await waitUntil(timeout: .seconds(20)) { seen.outputs.contains { if case .painted = $0 { true } else { false } } }
            window.write(Array("g".utf8)[...])

            await waitUntil(timeout: .seconds(20)) { seen.printed.contains(Self.question) }
            #expect(seen.printed.contains(Self.question))
            #expect(Self.text(at: answers).isEmpty)

            window.write(Array(reply.utf8)[...])

            await waitUntil(timeout: .seconds(20)) { Self.text(at: answers).contains(reply) }
            #expect(Self.text(at: answers) == reply)

            window.close()
            _ = await peer.ask(.close(id: 9, session: session.id))
        }
    }
}
