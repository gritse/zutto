//
//  HolderColorsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoAgent
@testable import ZuttoAgentTestSupport
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The colors of the Zutto on the Mac, told to its agent (`CatalogSettings.colors`),
/// reaching a real holder through its watch: its session takes them while no window
/// is there, and tells a program that asked (`CSI ? 2031 h`), and keeps them while a
/// window is there, whose colors count, until it is gone. The holder's shell is a script that asks to
/// be told and keeps what the terminal answers it in a file, so that a session no
/// window shows can be heard.
@Suite(.serialized)
@MainActor
struct HolderColorsTests {
    private static let light = "\u{1B}[?997;2n"
    private static let dark = "\u{1B}[?997;1n"

    /// A shell that asks to be told of other colors, and what is light or dark now,
    /// and writes everything the terminal answers into `answers`.
    private static func shell(writingInto answers: String, in folder: TemporaryFolder) throws -> String {
        let path = folder.url.path + "/listener.sh"
        let script = """
            #!/bin/sh
            stty raw -echo
            printf '\\033[?2031h\\033[?996n'
            exec /bin/cat > '\(answers)'
            """

        try Data(script.utf8).write(to: URL(fileURLWithPath: path))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path)

        return path
    }

    private static func text(at path: String) -> String {
        FileManager.default.contents(atPath: path).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    /// What the agent last said of whose window shows the session, as its subscriber
    /// heard.
    private static func window(of session: String, in peer: CatalogPeer) -> String? {
        peer.events.last { $0.event == CatalogEvent.statusWord && $0.windows?[session] != nil }?.windows?[session]
    }

    /// Without a window the colors are taken at once; while a window is there they
    /// are kept, and taken once it is gone.
    @Test func holderTakesTheColorsWhileNoWindowIsThere() async throws {
        let folder = try TemporaryFolder.short()
        let catalog = try TemporaryFolder()
        let answers = catalog.url.path + "/answers"
        let shell = try Self.shell(writingInto: answers, in: catalog)

        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon(catalog: catalog.url.path, socket: folder.url.path + "/d", holderShell: shell)
            let peer = try await CatalogSessions.subscriber(of: daemon)
            let session = try await CatalogSessions.newSession(peer, in: folder, sandbox)

            // The shell asked: the answer to its question says it was heard.
            await waitUntil(timeout: .seconds(20)) { !Self.text(at: answers).isEmpty }

            // No window: the colors are taken, and the program is told.
            var before = Self.text(at: answers).count

            #expect(await peer.ask(.settings(id: 4, CatalogSettings(colors: .lightSample)))?.status == SessionExitStatus.done)
            await waitUntil(timeout: .seconds(20)) { Self.text(at: answers).dropFirst(before).contains(Self.light) }

            #expect(String(Self.text(at: answers).dropFirst(before)) == Self.light)

            // A window: its colors count, and the agent's are kept for later.
            let window = HolderWindow(transport: try sandbox.transport(to: session.socket), hello: .current)

            await waitUntil(timeout: .seconds(20)) { (Self.window(of: session.id, in: peer) ?? "").isEmpty == false }

            before = Self.text(at: answers).count

            _ = await peer.ask(.settings(id: 5, CatalogSettings(colors: .sample)))

            // The window goes: the dark colors are taken now, and nothing came before.
            window.close()
            await waitUntil(timeout: .seconds(20)) { Self.text(at: answers).dropFirst(before).contains(Self.dark) }

            #expect(String(Self.text(at: answers).dropFirst(before)) == Self.dark)

            _ = await peer.ask(.close(id: 9, session: session.id))
        }
    }

    /// A holder watched after the colors were told has them: its program learns the
    /// light colors, whether it asked before they came or after.
    @Test func holderWatchedLaterHasTheColorsToldBefore() async throws {
        let folder = try TemporaryFolder.short()
        let catalog = try TemporaryFolder()
        let answers = catalog.url.path + "/answers"
        let shell = try Self.shell(writingInto: answers, in: catalog)

        try await SessionSandbox.run { sandbox in
            let daemon = try await sandbox.startDaemon(catalog: catalog.url.path, socket: folder.url.path + "/d", holderShell: shell)
            let peer = try await CatalogSessions.subscriber(of: daemon)

            #expect(await peer.ask(.settings(id: 4, CatalogSettings(colors: .lightSample)))?.status == SessionExitStatus.done)

            let session = try await CatalogSessions.newSession(peer, in: folder, sandbox)

            await waitUntil(timeout: .seconds(20)) { Self.text(at: answers).contains(Self.light) }

            #expect(Self.text(at: answers).contains(Self.light))

            _ = await peer.ask(.close(id: 9, session: session.id))
        }
    }
}
