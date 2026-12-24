//
//  ShellIntegrationTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Which programs get the shell integration, and what it changes in the variables a
/// shell is started with. No shell is started here.
struct ShellIntegrationTests {
    private static let scripts = "/Users/me/Library/Application Support/Zutto/Catalog/shell-integration/0123"

    private static let usual = ["HOME": "/Users/me", "PATH": "/usr/bin:/bin", "TERM": "xterm-256color"]

    // MARK: Which shells

    @Test(arguments: [
        ("/bin/zsh", IntegratedShell.zsh),
        ("/opt/homebrew/bin/zsh", .zsh),
        ("/opt/homebrew/bin/bash", .bash),
        ("/usr/local/bin/bash", .bash),
    ])
    func zshAndBashAreToldByTheirFilesName(executable: String, shell: IntegratedShell) {
        #expect(IntegratedShell(executable: executable, outdatedBash: "/bin/bash") == shell)
    }

    @Test(arguments: ["/bin/sh", "/bin/ash", "/usr/bin/fish", "/bin/dash", "/bin/cat", "/usr/bin/zsh-5.9", "/opt/bash/bin/rbash", ""])
    func otherProgramsGetNothing(executable: String) {
        #expect(IntegratedShell(executable: executable, outdatedBash: nil) == nil)
    }

    /// A Mac's own bash is 3.2, and is left as it is; the same path on Linux is the
    /// system's current bash.
    @Test func theBashThatComesWithAMacGetsNothing() {
        #expect(IntegratedShell(executable: "/bin/bash", outdatedBash: "/bin/bash") == nil)
        #expect(IntegratedShell(executable: "/bin/bash", outdatedBash: nil) == .bash)
    }

    /// The old bash is the file, whatever leads to it: a link to it in another
    /// folder gets nothing either, and a link of that name to another file does.
    @Test func theOldBashIsToldThroughALinkToo() throws {
        let folder = try TemporaryFolder()
        let old = folder.url.path + "/old/bash"
        let other = folder.url.path + "/new/bash"
        let linked = folder.url.path + "/linked"

        for (file, link) in [(old, linked + "/to-old/bash"), (other, linked + "/to-new/bash")] {
            try FileManager.default.createDirectory(atPath: (file as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(atPath: (link as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            try Data().write(to: URL(fileURLWithPath: file))
            try FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: file)
        }

        #expect(IntegratedShell(executable: old, outdatedBash: old) == nil)
        #expect(IntegratedShell(executable: linked + "/to-old/bash", outdatedBash: old) == nil)
        #expect(IntegratedShell(executable: linked + "/to-new/bash", outdatedBash: old) == .bash)
        #expect(IntegratedShell(executable: other, outdatedBash: old) == .bash)
    }

    // MARK: zsh

    @Test func zshIsToldTheScriptsFolderAsItsOwn() {
        var variables = Self.usual

        ShellIntegration.add(Self.scripts, for: .zsh, to: &variables)

        #expect(variables == Self.usual.merging(["ZDOTDIR": Self.scripts + "/zsh"]) { _, new in new })
    }

    @Test(arguments: ["/Users/me/.config/zsh", ""])
    func zshKeepsThePersonsOwnFolderToPutBack(folder: String) {
        var variables = Self.usual.merging(["ZDOTDIR": folder]) { _, new in new }

        ShellIntegration.add(Self.scripts, for: .zsh, to: &variables)

        #expect(variables["ZDOTDIR"] == Self.scripts + "/zsh")
        #expect(variables["ZUTTO_ZSH_ZDOTDIR"] == folder)
    }

    // MARK: bash

    @Test func bashIsStartedInPOSIXModeWithTheScriptAsItsFile() {
        var variables = Self.usual

        ShellIntegration.add(Self.scripts, for: .bash, to: &variables)

        #expect(variables == Self.usual.merging([
            "ENV": Self.scripts + "/bash/zutto.bash",
            "POSIXLY_CORRECT": "1",
        ]) { _, new in new })
    }

    /// The script puts the person's own `ENV` back, an empty one too. Where bash
    /// keeps its history is the script's to put right, so a history file the person
    /// names is theirs and nothing is said of one they do not name.
    @Test(arguments: ["/Users/me/.shrc", ""])
    func bashKeepsThePersonsOwnFileToPutBack(file: String) {
        var variables = Self.usual.merging(["ENV": file, "HISTFILE": "/Users/me/.history"]) { _, new in new }

        ShellIntegration.add(Self.scripts, for: .bash, to: &variables)

        #expect(variables["ENV"] == Self.scripts + "/bash/zutto.bash")
        #expect(variables["ZUTTO_BASH_ENV"] == file)
        #expect(variables["HISTFILE"] == "/Users/me/.history")
        #expect(variables.count == Self.usual.count + 4)
    }

    /// bash expands `ENV` as a text in double quotes before it reads the file it
    /// names: what it would expand is written with a backslash before it, and
    /// everything else as it is.
    @Test(arguments: [
        ("/tmp/My $tuff/s", #"/tmp/My \$tuff/s/bash/zutto.bash"#),
        ("/tmp/a`id`/s", #"/tmp/a\`id\`/s/bash/zutto.bash"#),
        (#"/tmp/a\b/s"#, #"/tmp/a\\b/s/bash/zutto.bash"#),
        // Also with a combining mark after it, which makes it another character to Swift.
        ("/tmp/a$\u{301}b/s", "/tmp/a\\$\u{301}b/s/bash/zutto.bash"),
        ("/tmp/a`\u{200D}b/s", "/tmp/a\\`\u{200D}b/s/bash/zutto.bash"),
        ("/tmp/it's \"a\" (b) ~ * # é/s", "/tmp/it's \"a\" (b) ~ * # é/s/bash/zutto.bash"),
    ])
    func bashIsToldAPathItWouldExpandWithBackslashes(scripts: String, told: String) {
        var variables = Self.usual

        ShellIntegration.add(scripts, for: .bash, to: &variables)

        #expect(variables["ENV"] == told)
    }

    /// What would make a start in POSIX mode show: the person's own POSIX mode, the
    /// options bash would drop or the script would switch off, and an exported
    /// function that POSIX mode refuses with an error.
    @Test(arguments: [
        ["POSIXLY_CORRECT": "1"],
        ["POSIXLY_CORRECT": ""],
        ["POSIX_PEDANTIC": "y"],
        ["SHELLOPTS": "braceexpand:nounset"],
        ["BASHOPTS": "checkwinsize:inherit_errexit"],
        ["BASHOPTS": "shift_verbose"],
        ["BASH_FUNC_my-func%%": "() {  echo hi\n}"],
        ["BASH_FUNC_set%%": "() {  echo hi\n}"],
        ["BASH_FUNC_2nd%%": "() {  echo hi\n}"],
        ["BASH_FUNC_my.func()": "() {  echo hi\n}"],
    ])
    func bashIsStartedPlainlyWhereAStartInPOSIXModeWouldShow(own: [String: String]) {
        let asked = Self.usual.merging(own) { _, new in new }.merging(["ENV": "/Users/me/.shrc"]) { _, new in new }
        var variables = asked

        ShellIntegration.add(Self.scripts, for: .bash, to: &variables)

        #expect(variables == asked)
    }

    /// Options and exported functions that a start in POSIX mode leaves as they are.
    @Test(arguments: [
        ["BASHOPTS": "checkwinsize:histappend"],
        ["BASH_FUNC_my_func%%": "() {  echo hi\n}"],
        ["BASH_FUNC__2nd%%": "() {  echo hi\n}"],
        ["BASH_FUNC_settle%%": "() {  echo hi\n}"],
        ["HOME": ""],
    ])
    func bashGetsItsScriptBesideWhatPOSIXModeLeavesAlone(own: [String: String]) {
        var variables = Self.usual.merging(own) { _, new in new }

        ShellIntegration.add(Self.scripts, for: .bash, to: &variables)

        #expect(variables["POSIXLY_CORRECT"] == "1")
        #expect(variables["ENV"] == Self.scripts + "/bash/zutto.bash")
    }

    // MARK: What was there before

    /// What a shell started with the integration left in the environment of the
    /// program that starts the next one is not handed on.
    @Test(arguments: IntegratedShell.allCases)
    func variablesOfOursFromBeforeAreDropped(shell: IntegratedShell) {
        let stale = ["ZUTTO_ZSH_ZDOTDIR": "/stale", "ZUTTO_BASH_ENV": "/stale", "ZUTTO_BASH_FROM_BEFORE": "1"]
        var variables = Self.usual.merging(stale) { _, new in new }
        var expected = Self.usual

        variables["HISTFILE"] = "/Users/me/.history"
        expected["HISTFILE"] = "/Users/me/.history"

        ShellIntegration.add(Self.scripts, for: shell, to: &variables)
        ShellIntegration.add(Self.scripts, for: shell, to: &expected)

        #expect(variables == expected)
    }

    /// The tool's folder is no variable of the integration's, and stays.
    @Test func otherVariablesOfZuttoStay() {
        var variables = Self.usual.merging(["ZUTTO_BIN_DIR": "/Users/me/bin"]) { _, new in new }

        ShellIntegration.add(Self.scripts, for: .zsh, to: &variables)

        #expect(variables["ZUTTO_BIN_DIR"] == "/Users/me/bin")
    }
}
