//
//  RealShell.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay

/// A shell that is installed on the machine the tests run on, for the tests of the
/// shell integration that have a real one read the scripts. A machine without it runs
/// none of them: a Mac has zsh and no bash the integration is for, and a Linux machine
/// may have either.
nonisolated struct RealShell: Sendable {
    let kind: IntegratedShell
    let path: String

    /// The zsh of this machine, if it has one that can be handed its script here
    /// (`ShellIntegration.suits`).
    static let zsh = ShellIntegration.suits(.zsh) ? found(.zsh) : nil

    /// What a test that is left out says, so that a run shows which shells it had
    /// none of: a run without a bash from 4.4 on has not tested the bash script.
    static let noZsh: Comment = "LEFT OUT: this machine has no zsh that can be handed the script"
    static let noBash: Comment = "LEFT OUT: this machine has no bash the integration is for (a Mac's own is 3.2)"
    static let noBashWithTitles: Comment = "LEFT OUT: this machine has no bash from 4.4 on, so the bash script's titles are NOT TESTED here"
    static let noShell: Comment = "LEFT OUT: this machine has neither a zsh nor a bash the integration is for"

    /// The bash of this machine, if it has one the integration is for: not a Mac's own.
    static let bash = found(.bash)

    /// That bash, if it is one the script sets titles in: from 4.4, which has `PS0`.
    static let bashWithTitles: RealShell? = {
        guard let bash, let version = bash.said(["-c", "echo $(( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] ))"]) else {
            return nil
        }

        return Int(version).map { $0 >= 404 } == true ? bash : nil
    }()

    /// Where a shell is looked for: where the systems and Homebrew put one.
    private static let folders = ["/bin", "/usr/bin", "/usr/local/bin", "/opt/homebrew/bin"]

    private static func found(_ kind: IntegratedShell) -> RealShell? {
        let paths = folders.map { $0 + "/" + kind.rawValue }

        for path in paths where FileManager.default.isExecutableFile(atPath: path) && IntegratedShell(executable: path) == kind {
            return RealShell(kind: kind, path: path)
        }

        return nil
    }

    /// The name a login shell is started under.
    var loginName: String {
        "-" + kind.rawValue
    }

    /// What the shell prints for these arguments, trimmed, or `nil` when it could not
    /// be run. It is waited for: for the one line that says the shell's version.
    private func said(_ arguments: [String]) -> String? {
        let program = Process()
        let output = Pipe()

        program.executableURL = URL(fileURLWithPath: path)
        program.arguments = arguments
        program.standardInput = FileHandle.nullDevice
        program.standardOutput = output
        program.standardError = FileHandle.nullDevice

        guard (try? program.run()) != nil else {
            return nil
        }

        let printed = output.fileHandleForReading.readDataToEndOfFile()

        program.waitUntilExit()

        return String(decoding: printed, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
