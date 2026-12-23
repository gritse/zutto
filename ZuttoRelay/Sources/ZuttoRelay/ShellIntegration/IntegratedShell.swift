//
//  IntegratedShell.swift
//  Zutto
//

import Foundation

/// A shell that Zutto's integration is written for (`ShellIntegration`): told by the
/// name of its program's file, as nothing is asked of the program itself.
nonisolated enum IntegratedShell: String, CaseIterable, Sendable {
    case zsh
    case bash

    /// The shell a program is, or `nil` for any other program, and for the bash that
    /// comes with the system where that one is too old (`Platform.outdatedBash`),
    /// also when it is reached through a link of another name or in another folder.
    ///
    /// The shell is the one the path names, as a program that is started under another
    /// name may be another shell by it. Whether it is the system's old bash is asked
    /// of the file the path leads to.
    ///
    /// - Parameter outdatedBash: The path of that bash. A test says it, to be about
    ///   either system on both.
    init?(executable: String, outdatedBash: String? = Platform.outdatedBash) {
        guard let name = executable.split(separator: "/").last, let shell = IntegratedShell(rawValue: String(name)) else {
            return nil
        }

        if shell == .bash, let outdatedBash, Self.file(executable) == Self.file(outdatedBash) {
            return nil
        }

        self = shell
    }

    /// The file a path leads to, its links followed.
    private static func file(_ path: String) -> String {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().path
    }
}
