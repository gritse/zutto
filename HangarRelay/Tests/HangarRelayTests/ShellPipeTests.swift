//
//  ShellPipeTests.swift
//  HangarTests
//

import Foundation
import SwiftTerm
import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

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

    /// The reason is put in as the system gives it, and no shell is reported as ended.
    @Test func shellThatCouldNotBeStartedIsPutInWithTheReason() async {
        let inbox = RelayInbox()
        let pipe = ShellPipe(inbox: inbox)

        pipe.processFailedToStart(LocalProcess(delegate: pipe), error: .forkFailed(EAGAIN))

        #expect(await inputs(of: inbox) == [.shellFailedToStart("forkFailed(\(EAGAIN))")])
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
