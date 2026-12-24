//
//  ShellIntegrationDirectoryTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The signal a real shell sends with its script at each prompt, which says that the
/// shell may be in another folder (`PromptSignal`), on a pty, as the session side
/// reads it: each test only where its shell is installed (`RealShell`). What the
/// shell printed is read as it came, to see where in it the signal is.
@MainActor
struct ShellIntegrationDirectoryTests {
    /// The shells of this machine the scripts are for.
    private static let shells = [RealShell.zsh, RealShell.bashWithTitles].compactMap { $0?.kind }

    private static func shell(_ kind: IntegratedShell) throws -> RealShell {
        try #require(kind == .zsh ? RealShell.zsh : RealShell.bashWithTitles)
    }

    /// A prompt without a title of its own, for either shell.
    private static let plainPrompt = [".zshrc": "PS1='%# '\n", ".bash_profile": "PS1='> '\n"]

    /// The signal as it travels, and the empty title that follows it at a prompt.
    private static let signal = String(decoding: PromptSignal.bytes, as: UTF8.self)
    private static let noTitle = "\u{1B}]2;\u{07}"

    /// How often a text is in another.
    private static func count(of piece: String, in text: String) -> Int {
        text.components(separatedBy: piece).count - 1
    }

    /// Types a command that prints a word the typed line does not have, and waits
    /// until the shell printed it: everything typed before it has run by then.
    private static func wait(for word: String, in shell: ShellOnAPty) async {
        let middle = word.index(after: word.startIndex)

        shell.type("echo " + word[..<middle] + "''" + word[middle...])

        await waitUntil(timeout: ShellOnAPty.patience) { shell.seen.printed.contains(word + "\r\n") }
    }

    // MARK: Both shells

    /// At each prompt the shell sends the signal and, right after it in the same
    /// write, takes its title down: the session side says first that the shell may
    /// be elsewhere and then that there is no title. The signal is sent nowhere else.
    @Test(.enabled(if: !shells.isEmpty, RealShell.noShell), arguments: shells)
    func eachPromptSendsTheSignalJustBeforeItTakesItsTitleDown(kind: IntegratedShell) async throws {
        let home = try ShellHome(files: Self.plainPrompt)

        try await ShellOnAPty.run(try Self.shell(kind), in: home) { shell in
            shell.type("cd /")
            shell.type("cat")

            await shell.waitForTitle("cat")

            shell.endInput()

            await shell.waitForTitle("")
            await waitUntil(timeout: ShellOnAPty.patience) { shell.seen.directoryReports >= 3 }

            let printed = shell.seen.printed
            let outputs = shell.seen.outputs

            // The first prompt, the one after `cd` and the one after `cat`.
            #expect(Self.count(of: Self.signal + Self.noTitle, in: printed) == 3)
            #expect(Self.count(of: Self.signal, in: printed) == 3)
            #expect(Self.count(of: Self.noTitle, in: printed) == 3)
            #expect(shell.seen.directoryReports == 3)

            for index in outputs.indices where outputs[index] == .titleChanged("") {
                #expect(index > 0 && outputs[index - 1] == .directoryReported)
            }

            #expect(shell.titlesThatSaySomething.last == "cat")
            #expect(shell.title == "")
        }
    }

    /// A shell started plainly sends none.
    @Test(.enabled(if: !shells.isEmpty, RealShell.noShell), arguments: shells)
    func shellStartedPlainlySendsNoSignal(kind: IntegratedShell) async throws {
        let home = try ShellHome(files: Self.plainPrompt)

        try await ShellOnAPty.run(try Self.shell(kind), in: home, integrated: false) { shell in
            shell.type("cd /")

            await Self.wait(for: "done", in: shell)

            #expect(!shell.seen.printed.contains(Self.signal))
            #expect(shell.seen.directoryReports == 0)
        }
    }

    /// Once the person's own setup took our part out of what runs before a prompt,
    /// nothing of ours runs there, and the signal is not sent any more: the folder
    /// then follows as in a shell started plainly.
    @Test(.enabled(if: !shells.isEmpty, RealShell.noShell), arguments: shells)
    func noSignalOnceThePromptHookIsGone(kind: IntegratedShell) async throws {
        let home = try ShellHome(files: Self.plainPrompt)

        try await ShellOnAPty.run(try Self.shell(kind), in: home) { shell in
            shell.type(kind == .zsh ? "precmd_functions=()" : "PROMPT_COMMAND=")
            shell.type("cd /")

            await Self.wait(for: "done", in: shell)

            try await Task.sleep(for: .milliseconds(200))

            // The first prompt's alone.
            #expect(Self.count(of: Self.signal, in: shell.seen.printed) == 1)
            #expect(shell.seen.directoryReports == 1)
        }
    }

    /// A folder the person's own setup reports at the prompt, OSC 7, is sent as they
    /// wrote it and after our signal, which is no report of a folder and takes none
    /// away: a terminal keeps theirs.
    @Test(.enabled(if: !shells.isEmpty, RealShell.noShell), arguments: shells)
    func folderThePersonsPromptReportsComesAfterTheSignalAsTheyWroteIt(kind: IntegratedShell) async throws {
        let home = try ShellHome(files: [
            ".zshrc": #"""
            PS1='%# '
            autoload -Uz add-zsh-hook
            say_folder() { print -n "\e]7;file://host$PWD\a" }
            add-zsh-hook precmd say_folder

            """#,
            ".bash_profile": #"""
            PS1='> '
            unset PROMPT_COMMAND
            PROMPT_COMMAND='printf "\e]7;file://host%s\a" "$PWD"'

            """#,
        ])

        try await ShellOnAPty.run(try Self.shell(kind), in: home) { shell in
            shell.type("cd /")

            let theirs = "\u{1B}]7;file://host/\u{07}"

            await Self.wait(for: "done", in: shell)

            // Theirs is the last thing a prompt sends: once the last prompt's is in,
            // ours for that prompt is too. The prompt after `cd` and the last one.
            await waitUntil(timeout: ShellOnAPty.patience) { Self.count(of: theirs, in: shell.seen.printed) >= 2 }

            let printed = shell.seen.printed
            let lastSignal = try #require(printed.range(of: Self.signal, options: .backwards))
            let lastOfTheirs = try #require(printed.range(of: theirs, options: .backwards))

            #expect(Self.count(of: theirs, in: printed) == 2)
            #expect(Self.count(of: Self.signal, in: printed) == 3)
            #expect(lastSignal.lowerBound < lastOfTheirs.lowerBound)

            // Said once for each read of the output, however many prompts were in it.
            #expect(shell.seen.directoryReports >= 1)
        }
    }

    // MARK: bash

    /// Where the person's setup leaves bash no room for a command's title, our part
    /// still runs before the prompt, and sends the signal: the folder follows at once
    /// all the same.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles), arguments: [
        "readonly PS0",
        "readonly HISTTIMEFORMAT='%F %T '",
        "shopt -u promptvars",
        "set +o history",
    ])
    func bashSendsTheSignalAlsoWhereItCanSetNoTitle(line: String) async throws {
        let bash = try #require(RealShell.bashWithTitles)
        let home = try ShellHome(files: [".bash_profile": "PS1='> '\n\(line)\n"])

        try await ShellOnAPty.run(bash, in: home) { shell in
            shell.type("cd /")

            await Self.wait(for: "done", in: shell)
            await waitUntil(timeout: ShellOnAPty.patience) { Self.count(of: Self.signal, in: shell.seen.printed) >= 3 }

            #expect(Self.count(of: Self.signal + Self.noTitle, in: shell.seen.printed) == 3)
            #expect(shell.titlesThatSaySomething.isEmpty)
        }
    }

    /// What runs before the prompt made read-only takes no entry of ours: such a
    /// shell sends no signal, and its folder follows as in a shell started plainly.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles))
    func bashWhosePromptCommandIsReadOnlySendsNoSignal() async throws {
        let bash = try #require(RealShell.bashWithTitles)
        let home = try ShellHome(files: [".bash_profile": "PS1='> '\nreadonly PROMPT_COMMAND\n"])

        try await ShellOnAPty.run(bash, in: home, waitsForATitle: false) { shell in
            shell.type("cd /")

            await Self.wait(for: "done", in: shell)

            #expect(!shell.seen.printed.contains(Self.signal))
            #expect(!shell.seen.printed.contains("readonly variable"))
        }
    }

    /// A shell started inside that was handed our entry with an exported
    /// `PROMPT_COMMAND` has nothing else of ours, and sends no signal: it is not the
    /// shell whose folder the tab shows. Out here the signal goes on.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles))
    func bashInsideThatWasHandedTheExportedEntrySendsNoSignal() async throws {
        let bash = try #require(RealShell.bashWithTitles)

        let home = try ShellHome(files: [
            ".bash_profile": "PS1='> '\nunset PROMPT_COMMAND\nexport PROMPT_COMMAND='true'\nexport PS0=''\n",
        ])

        try await ShellOnAPty.run(bash, in: home) { shell in
            shell.type("\(bash.path) --norc --noprofile")
            shell.type("cd /")
            shell.type("echo in''side")
            shell.type("exit 0")

            await waitUntil(timeout: ShellOnAPty.patience) { shell.seen.printed.contains("inside\r\n") }
            await Self.wait(for: "back", in: shell)
            await waitUntil(timeout: ShellOnAPty.patience) { Self.count(of: Self.signal, in: shell.seen.printed) >= 3 }

            try await Task.sleep(for: .milliseconds(200))

            // The first prompt, the one after the shell inside ended, and the last.
            #expect(Self.count(of: Self.signal, in: shell.seen.printed) == 3)
        }
    }
}
