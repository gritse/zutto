//
//  ShellPipeTests.swift
//  HangarTests
//

import Darwin
import SwiftTerm
import Testing
@testable import Hangar

/// The pipe is told what SwiftTerm would tell it about a shell, by hand. The process is
/// never started.
struct ShellPipeTests {
    /// What was put into the inbox, once it is closed.
    private func inputs(of inbox: RelayInbox) async -> [RelayInput] {
        inbox.close()

        var inputs: [RelayInput] = []

        for await input in inbox.inputs {
            inputs.append(input)
        }

        return inputs
    }

    @Test func outputAndTheEndOfTheShellArePutInAsTheyCome() async {
        let inbox = RelayInbox()
        let pipe = ShellPipe(inbox: inbox)
        let process = LocalProcess(delegate: pipe)

        pipe.dataReceived(slice: [1, 2, 3][...])
        pipe.dataReceived(slice: [4][...])
        pipe.processTerminated(process, exitCode: 2)

        #expect(await inputs(of: inbox) == [.shellPrinted([1, 2, 3]), .shellPrinted([4]), .shellExited(code: 2)])
    }

    @Test func shellThatASignalEndedHasNoExitCode() async {
        let inbox = RelayInbox()
        let pipe = ShellPipe(inbox: inbox)

        pipe.processTerminated(LocalProcess(delegate: pipe), exitCode: nil)

        #expect(await inputs(of: inbox) == [.shellExited(code: nil)])
    }

    /// The terminal says that no shell could be started, and no shell is reported as ended.
    @Test func shellThatCouldNotBeStartedIsSaidInTheTerminal() async throws {
        let inbox = RelayInbox()
        let pipe = ShellPipe(inbox: inbox)

        pipe.processFailedToStart(LocalProcess(delegate: pipe), error: .forkFailed(EAGAIN))

        let inputs = await inputs(of: inbox)

        guard case .appPrinted(let bytes) = try #require(inputs.first), inputs.count == 1 else {
            Issue.record("The app was to print one message, but \(inputs) was put in")
            return
        }

        let message = String(decoding: bytes, as: UTF8.self)

        #expect(message.hasPrefix("\r\n"))
        #expect(message.hasSuffix("\r\n"))
        #expect(message.contains("forkFailed"))
    }

    @Test func ptyGetsTheSizeThatWasToldLast() {
        let pipe = ShellPipe(inbox: RelayInbox())
        let size = TerminalSize(cols: 120, rows: 40, cellWidth: 16, cellHeight: 36)

        #expect(pipe.getWindowSize().ws_col == 0)

        pipe.windowSize = size.winsize

        #expect(pipe.getWindowSize().ws_col == 120)
        #expect(pipe.getWindowSize().ws_row == 40)
        #expect(pipe.getWindowSize().ws_xpixel == 1920)
        #expect(pipe.getWindowSize().ws_ypixel == 1440)
    }
}
