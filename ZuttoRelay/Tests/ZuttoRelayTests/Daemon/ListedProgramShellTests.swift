//
//  ListedProgramShellTests.swift
//  ZuttoRelayTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The line that starts a listed program again (`ListedProgram.line`), read by the
/// real shells of the machine the tests run on, each test only where its shell is
/// installed: the program the line starts must be handed the arguments the line was
/// made from, to the letter, also where the person has a function or an alias of
/// the program's name that adds an argument of its own.
struct ListedProgramShellTests {
    /// Arguments with everything a shell would read as more than itself, and a
    /// single quote with a combining mark or a joiner after it, which is another
    /// character to Swift and the same quote to a shell.
    private static let arguments = [
        "lister", "--path=/x/y", "two words", "it's", "$HOME", "$(echo no)", "`echo no`", "*", "~", "~root", "=ls", "%self",
        "", "a;b", "a|b&c", "{a,b}", "a#b", "#c", "!!", "-n", #""q""#, "<in", ">out", "(x)", "[a-z]", "a?", "żółw 🐢", " ",
        "a'\u{301}b", "'\u{200D}", "e\u{301}'\u{301}'",
    ]

    /// Where a shell is looked for: where the systems and Homebrew put one.
    private static func shell(_ name: String) -> String? {
        let folders = ["/bin", "/usr/bin", "/usr/local/bin", "/opt/homebrew/bin"]

        return folders.map { $0 + "/" + name }.first(where: FileManager.default.isExecutableFile)
    }

    private static let zsh = shell("zsh")
    private static let bash = shell("bash")
    private static let fish = shell("fish")

    private static let noZsh: Comment = "LEFT OUT: this machine has no zsh, so the line is NOT TESTED in zsh here"
    private static let noBash: Comment = "LEFT OUT: this machine has no bash, so the line is NOT TESTED in bash here"
    private static let noFish: Comment = "LEFT OUT: this machine has no fish, so the line is NOT TESTED in fish here"

    /// A function of the program's name, as a person may have one, in zsh and bash,
    /// and in fish, whose aliases are functions too.
    private static let function = """
    lister() {
      command lister from-the-function "$@"
    }
    """

    private static let fishFunction = """
    function lister
      command lister from-the-function $argv
    end
    """

    /// What the program `lister` prints when a shell reads a script that defines the
    /// function and then says the line: each argument it was handed in brackets, on
    /// a line of its own.
    private static func handed(by shell: String, defining function: String, line: String) async throws -> [String] {
        let folder = try TemporaryFolder()
        let program = folder.url.appending(path: "bin/lister")
        let script = folder.url.appending(path: "script")

        try FileManager.default.createDirectory(at: program.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\nfor a in \"$@\"; do printf '[%s]\\n' \"$a\"; done\n".utf8).write(to: program)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: program.path)
        try Data((function + "\n" + line + "\n").utf8).write(to: script)

        let run = try await ToolRun.result(
            of: shell,
            arguments: [script.path],
            environment: ["HOME": folder.url.path, "PATH": program.deletingLastPathComponent().path + ":/usr/bin:/bin"]
        )

        #expect(run.status == 0, "\(String(decoding: run.errors, as: UTF8.self))")
        #expect(run.errors.isEmpty, "\(String(decoding: run.errors, as: UTF8.self))")

        return String(decoding: run.output, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init)
    }

    private static func expectTheArguments(readBy shell: String, defining function: String) async throws {
        let line = try #require(ListedProgram.line(for: arguments, among: ["lister"]) { _ in false })
        let alone = try #require(ListedProgram.line(for: ["lister"], among: ["lister"]) { _ in false })

        // With arguments, the function is passed over: it made them, and would add
        // its own again.
        // To the letter is by Unicode scalars: two texts that differ in them can be
        // the same characters to Swift.
        let read = try await handed(by: shell, defining: function, line: line)

        #expect(read.map { Array($0.unicodeScalars) } == arguments.dropFirst().map { Array("[\($0)]".unicodeScalars) })

        // Alone, the program is started as the person starts it.
        #expect(try await handed(by: shell, defining: function, line: alone) == ["[from-the-function]"])
    }

    /// What the program `lister` prints when an interactive shell, which is the one
    /// that reads aliases, is handed the line, with an alias of the program's name in
    /// the file it reads at its start. Only what the program printed counts: without
    /// a terminal, a shell may say so on its way.
    private static func handedByAnInteractive(_ shell: String, startFile: String, line: String) async throws -> [String] {
        let folder = try TemporaryFolder()
        let program = folder.url.appending(path: "bin/lister")

        try FileManager.default.createDirectory(at: program.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\nfor a in \"$@\"; do printf '[%s]\\n' \"$a\"; done\n".utf8).write(to: program)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: program.path)
        try Data("alias lister='lister from-the-alias'\n".utf8).write(to: folder.url.appending(path: startFile))

        let run = try await ToolRun.result(
            of: shell,
            arguments: ["-i", "-c", line],
            environment: ["HOME": folder.url.path, "PATH": program.deletingLastPathComponent().path + ":/usr/bin:/bin"]
        )

        #expect(run.status == 0, "\(String(decoding: run.errors, as: UTF8.self))")

        return String(decoding: run.output, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false).dropLast().map(String.init)
    }

    /// An alias applies as a function does: to the program alone, and not behind
    /// `command`, where it would add its own to the arguments it made.
    private static func expectTheAlias(readBy shell: String, startFile: String) async throws {
        let line = try #require(ListedProgram.line(for: ["lister", "from-the-alias", "two words"], among: ["lister"]) { _ in false })
        let alone = try #require(ListedProgram.line(for: ["lister"], among: ["lister"]) { _ in false })

        #expect(try await handedByAnInteractive(shell, startFile: startFile, line: line) == ["[from-the-alias]", "[two words]"])
        #expect(try await handedByAnInteractive(shell, startFile: startFile, line: alone) == ["[from-the-alias]"])
    }

    @Test(.enabled(if: zsh != nil, noZsh))
    func anAliasInAnInteractiveZshAddsItsArgumentOnce() async throws {
        try await Self.expectTheAlias(readBy: try #require(Self.zsh), startFile: ".zshrc")
    }

    @Test(.enabled(if: bash != nil, noBash))
    func anAliasInAnInteractiveBashAddsItsArgumentOnce() async throws {
        try await Self.expectTheAlias(readBy: try #require(Self.bash), startFile: ".bashrc")
    }

    @Test(.enabled(if: zsh != nil, noZsh))
    func zshReadsTheLineAsTheArguments() async throws {
        try await Self.expectTheArguments(readBy: try #require(Self.zsh), defining: Self.function)
    }

    @Test(.enabled(if: bash != nil, noBash))
    func bashReadsTheLineAsTheArguments() async throws {
        try await Self.expectTheArguments(readBy: try #require(Self.bash), defining: Self.function)
    }

    @Test(.enabled(if: fish != nil, noFish))
    func fishReadsTheLineAsTheArguments() async throws {
        try await Self.expectTheArguments(readBy: try #require(Self.fish), defining: Self.fishFunction)
    }
}
