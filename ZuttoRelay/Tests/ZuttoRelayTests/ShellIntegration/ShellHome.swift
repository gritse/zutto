//
//  ShellHome.swift
//  ZuttoTests
//

import Foundation
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A home folder of a test's own for a real shell, with the startup files the test
/// gives it, and the scripts of the shell integration written beside it, in a folder
/// with a space in its path, as Application Support has.
struct ShellHome {
    private let folder: TemporaryFolder

    /// The scripts' folder, as `ShellIntegration.write(under:)` made it.
    let scripts: String

    /// - Parameter files: The files of the home folder, by their paths in it.
    init(files: [String: String] = [:]) throws {
        folder = try TemporaryFolder()

        let place = folder.url.path + "/Application Support/shell-integration"

        guard let scripts = ShellIntegration.write(under: place) else {
            throw CocoaError(.fileWriteUnknown)
        }

        self.scripts = scripts

        try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)

        for (name, text) in files {
            let file = URL(fileURLWithPath: path + "/" + name)

            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
        }
    }

    /// The home folder itself.
    var path: String {
        folder.url.path + "/home"
    }

    /// What a shell is started with here: next to nothing, so that what it does never
    /// depends on who runs the tests.
    ///
    /// - Parameters:
    ///   - integrated: Whether the shell is to read its script.
    ///   - own: What the person has in the environment, beside the usual.
    func variables(for shell: RealShell, integrated: Bool, own: [String: String] = [:]) -> [String: String] {
        let usual = [
            "HOME": path,
            "LANG": "en_US.UTF-8",
            "LOGNAME": "tester",
            "PATH": "/usr/bin:/bin",
            "TERM": TerminalVariables.terminalType,
            "TERM_PROGRAM": TerminalVariables.programName,
            "USER": "tester",
        ]

        var variables = usual.merging(own) { _, own in own }

        if integrated {
            ShellIntegration.add(scripts, for: shell.kind, to: &variables)
        }

        return variables
    }

    /// What a file in the home folder says, or nothing when it is not there.
    func text(of name: String) -> String {
        FileManager.default.contents(atPath: path + "/" + name).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    /// Takes every right to a file in the home folder away, the person's own too.
    func makeUnreadable(_ name: String) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: path + "/" + name)
    }

    func remove(_ name: String) {
        try? FileManager.default.removeItem(atPath: path + "/" + name)
    }
}
