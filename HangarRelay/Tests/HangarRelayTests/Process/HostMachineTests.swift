//
//  HostMachineTests.swift
//  HangarTests
//

import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

/// What is read from the system about the machine a session's process runs on: here
/// the machine the tests run on, which has an account for whoever runs them.
struct HostMachineTests {
    @Test func thisMachineHasAnAccountWithANameAHomeFolderAndAShell() throws {
        let account = try #require(HostAccount.current)

        #expect(!account.name.isEmpty)
        #expect(account.home.hasPrefix("/"))
        #expect(account.shell.hasPrefix("/"))
        #expect(HostMachine.thisOne.account == account)
    }

    /// Asked again and again, the answer is the same: the texts are copied out of
    /// the room the system wrote them into, and do not point into it.
    @Test func accountIsTheSameHoweverOftenItIsAsked() {
        let first = HostAccount.current

        for _ in 1...200 {
            #expect(HostAccount.current == first)
        }
    }

    @Test func programThatCanBeRunIsToldFromAFolderAndFromNothing() {
        let machine = HostMachine.thisOne

        #expect(machine.canRun("/bin/sh"))
        #expect(!machine.canRun("/bin"))
        #expect(!machine.canRun("/nonexistent/shell"))
    }

    /// The shell this machine would give a window that names none is one that can
    /// be run, started as a login shell.
    @Test func shellChosenOnThisMachineCanBeRun() {
        let machine = HostMachine.thisOne
        let shell = HostShell(ShellStart(), on: machine)

        #expect(machine.canRun(shell.executable))
        #expect(shell.name.hasPrefix("-"))
        #expect(shell.directory.hasPrefix("/"))
    }
}
