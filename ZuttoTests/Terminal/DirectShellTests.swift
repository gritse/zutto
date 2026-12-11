//
//  DirectShellTests.swift
//  ZuttoTests
//

import AppKit
import SwiftTerm
import Testing
@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The shell of a tab whose view runs it, in the old view.
@MainActor
struct DirectShellTests {
    /// What the shell is started with: the pty on its standard three and nothing
    /// of the app's, also a descriptor the app has open without close-on-exec, as
    /// a framework opens one (Metal's caches). `/bin/ls` in `/dev/fd` lists its own
    /// descriptors: the three, and what it opens to read the folder.
    @Test func shellGetsNothingOfTheAppsButItsTerminal() async throws {
        let inherited = open("/dev/null", O_RDONLY)

        defer {
            close(inherited)
        }

        #expect(!DescriptorPipes.isClosedOnExec(inherited))

        let terminal = ZuttoTerminalView(frame: CGRect(x: 0, y: 0, width: 800, height: 600))
        let shell = DirectShell(terminal: terminal)
        let ended = Flag()
        let screen = { terminal.terminalContentSnapshot(region: .all)?.rows.map(\.text).joined(separator: "\n") ?? "" }

        shell.onExit = { _ in ended.raise() }
        shell.start(executable: "/bin/ls", environment: ["LANG=C"], name: "ls", directory: "/dev/fd")

        await waitUntil(timeout: .seconds(20)) { ended.isRaised }

        let listed = screen().split { !$0.isNumber }.compactMap { Int32($0) }

        #expect(ended.isRaised)
        #expect(listed.count == SystemByHand.descriptorsLsHasOfItsOwn, "ls printed \(screen().debugDescription)")
        #expect(!listed.contains(inherited))
    }
}
