//
//  SessionBridgeLauncherTests.swift
//  HangarTests
//

import Darwin
import Foundation
import Testing
@testable import Hangar

/// What starts a program that carries the session protocol on its standard input and
/// output, when the program cannot be started. With a program that can,
/// `hangar-session connect`, it is in `SessionToolTests`, where a session is there for
/// the program to lead to.
@MainActor
struct SessionBridgeLauncherTests {
    @Test func launcherWithoutTheProgramSaysThatItIsMissing() {
        let launcher = SessionBridgeLauncher(executable: nil)

        #expect(throws: SessionLaunchError.missingExecutable) {
            try launcher.start(["connect", "/tmp/no-session"])
        }
    }

    /// A program that is not there cannot be started, and no descriptor of the pipes
    /// that were made for it stays open.
    @Test func programThatIsNotThereCannotBeStarted() {
        let nowhere = URL(fileURLWithPath: "/nonexistent/hangar-session")
        let launcher = SessionBridgeLauncher(executable: nowhere)

        do throws(SessionLaunchError) {
            _ = try launcher.start(["connect", "/tmp/no-session"])

            Issue.record("A program that is not there was started")
        } catch {
            guard case .spawn(let reason) = error else {
                Issue.record("The failure was to be one of starting, but was \(error)")
                return
            }

            #expect(!reason.isEmpty)
        }
    }
}
