//
//  ShellPipe.swift
//  Hangar
//

import Foundation
import SwiftTerm
import Synchronization

/// What a shell's `LocalProcess` tells, put into the relay's inbox. SwiftTerm calls it
/// on threads of its own: with the output on the thread that reads the pty, and with the
/// end of the shell on a queue, after the last of the output.
nonisolated final class ShellPipe: LocalProcessDelegate, Sendable {
    private let inbox: RelayInbox

    /// The size the pty gets when the shell starts.
    private let size = Mutex(winsize())

    init(inbox: RelayInbox) {
        self.inbox = inbox
    }

    var windowSize: winsize {
        get {
            size.withLock { $0 }
        }
        set {
            size.withLock { $0 = newValue }
        }
    }

    func dataReceived(slice: ArraySlice<UInt8>) {
        inbox.shellPrinted(Array(slice))
    }

    func processTerminated(_ source: LocalProcess, exitCode: Int32?) {
        inbox.put(.shellExited(code: exitCode))
    }

    /// The shell could not be started: there is no pty, or no process. No shell is
    /// reported as ended.
    func processFailedToStart(_ source: LocalProcess, error: LocalProcessError) {
        inbox.put(.shellFailedToStart(String(describing: error)))
    }

    func getWindowSize() -> winsize {
        windowSize
    }
}
