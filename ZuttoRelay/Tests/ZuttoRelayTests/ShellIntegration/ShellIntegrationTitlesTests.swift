//
//  ShellIntegrationTitlesTests.swift
//  ZuttoTests
//

import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The titles a real shell sets with its script, on a pty, as the session side reads
/// them: each test only where its shell is installed (`RealShell`). A shell is at its
/// first prompt when a test begins to type, and a command whose title a test is about
/// waits for the end of its input (`ShellOnAPty`).
@MainActor
struct ShellIntegrationTitlesTests {
    /// The shells of this machine the scripts set titles in.
    private static let shells = [RealShell.zsh, RealShell.bashWithTitles].compactMap { $0?.kind }

    private static func shell(_ kind: IntegratedShell) throws -> RealShell {
        try #require(kind == .zsh ? RealShell.zsh : RealShell.bashWithTitles)
    }

    /// A prompt without a title of its own, for either shell.
    private static let plainPrompt = [".zshrc": "PS1='%# '\n", ".bash_profile": "PS1='> '\n"]

    // MARK: Both shells

    @Test(.enabled(if: !shells.isEmpty, RealShell.noShell), arguments: shells)
    func commandIsTheTitleWhileItRunsAndNoneAtThePrompt(kind: IntegratedShell) async throws {
        let home = try ShellHome(files: Self.plainPrompt)

        try await ShellOnAPty.run(try Self.shell(kind), in: home) { shell in
            #expect(shell.titles == [""])

            shell.type("cat")

            await shell.waitForTitle("cat")

            #expect(shell.title == "cat")

            shell.endInput()

            await shell.waitForTitle("")

            #expect(shell.titles == ["", "cat", ""])
        }
    }

    /// The first line of what was typed, without the blanks before it, cut where a
    /// title would be longer than a tab ever shows.
    @Test(.enabled(if: !shells.isEmpty, RealShell.noShell), arguments: shells)
    func titleIsTheFirstLineOfTheCommandCutToItsLength(kind: IntegratedShell) async throws {
        let home = try ShellHome(files: Self.plainPrompt)
        let long = ": " + String(repeating: "word ", count: 80) + "; cat"
        let cut = String(long.prefix(256))

        try await ShellOnAPty.run(try Self.shell(kind), in: home) { shell in
            shell.type("  cat; echo 'two")
            shell.type("three'")

            await shell.waitForTitle("cat; echo 'two")

            shell.endInput()

            await shell.waitForTitle("")

            shell.type(long)

            await shell.waitForTitle(cut)

            shell.endInput()

            await shell.waitForTitle("")

            #expect(shell.titlesThatSaySomething == ["cat; echo 'two", cut])
        }
    }

    /// A title of the person's own, set at the prompt, comes after ours and stays, and
    /// what runs before their prompt still sees how the command before it ended.
    @Test(.enabled(if: !shells.isEmpty, RealShell.noShell), arguments: shells)
    func thePersonsOwnTitleStaysAndTheirPromptStillSeesTheStatus(kind: IntegratedShell) async throws {
        let home = try ShellHome(files: [
            ".zshrc": #"""
            PS1='%# '
            autoload -Uz add-zsh-hook
            say_status() { echo "status $?" >> $HOME/status.log }
            say_title() { print -n '\e]2;mine\a' }
            add-zsh-hook precmd say_status
            add-zsh-hook precmd say_title

            """#,
            ".bash_profile": #"""
            PS1='\[\e]2;mine\a\]> '
            PROMPT_COMMAND='echo "status $?" >> "$HOME/status.log"'

            """#,
        ])

        try await ShellOnAPty.run(try Self.shell(kind), in: home) { shell in
            await shell.waitForTitle("mine")

            for command in ["cat; false", "cat; true"] {
                shell.type(command)

                await shell.waitForTitle(command)

                shell.endInput()

                await shell.waitForTitle("mine")
            }

            #expect(shell.titlesThatSaySomething == ["mine", "cat; false", "mine", "cat; true", "mine"])
            #expect(home.text(of: "status.log") == "status 0\nstatus 1\nstatus 0\n")
        }
    }

    /// A person's trap for commands that fail goes off as often as in a shell started
    /// plainly: handing the status on to what follows does not count as a failure.
    @Test(.enabled(if: !shells.isEmpty, RealShell.noShell), arguments: shells)
    func commandThatFailsSetsOffThePersonsTrapAsOftenAsInAPlainShell(kind: IntegratedShell) async throws {
        var logs: [String] = []

        for integrated in [false, true] {
            let home = try ShellHome(files: [
                ".zshrc": #"""
                PS1='%# '
                autoload -Uz add-zsh-hook
                say_status() { echo "status $?" >> $HOME/status.log }
                add-zsh-hook precmd say_status
                TRAPZERR() { echo failed >> $HOME/status.log }

                """#,
                ".bash_profile": #"""
                PS1='> '
                PROMPT_COMMAND='echo "status $?" >> "$HOME/status.log"'
                trap 'echo failed >> "$HOME/status.log"' ERR

                """#,
            ])

            try await ShellOnAPty.run(try Self.shell(kind), in: home, integrated: integrated) { shell in
                shell.type("false")
                shell.type("exit 0")

                await shell.waitForItsEnd()

                logs.append(home.text(of: "status.log"))
            }
        }

        #expect(logs.first == "status 0\nfailed\nstatus 1\n")
        #expect(logs.last == logs.first)
    }

    /// What the person's own prompt code reads of the command before it, how it ended
    /// and how each part of its pipeline did, is what it reads in a shell started
    /// plainly.
    @Test(.enabled(if: !shells.isEmpty, RealShell.noShell), arguments: shells)
    func personsPromptReadsTheStatusOfEachPartOfAPipelineAsInAPlainShell(kind: IntegratedShell) async throws {
        var logs: [String] = []

        for integrated in [false, true] {
            let home = try ShellHome(files: [
                ".zshrc": #"""
                PS1='%# '
                autoload -Uz add-zsh-hook
                say_status() { echo "status $? parts $pipestatus" >> $HOME/status.log }
                add-zsh-hook precmd say_status

                """#,
                ".bash_profile": #"""
                PS1='> '
                unset PROMPT_COMMAND
                PROMPT_COMMAND=('echo "status $? parts ${PIPESTATUS[*]}" >> "$HOME/status.log"')

                """#,
            ])

            try await ShellOnAPty.run(try Self.shell(kind), in: home, integrated: integrated) { shell in
                shell.type("false | true | (exit 3)")
                shell.type("(exit 4) | true")
                shell.type("exit 0")

                await shell.waitForItsEnd()

                logs.append(home.text(of: "status.log"))
            }
        }

        #expect(logs.first?.hasSuffix("status 3 parts 1 0 3\nstatus 0 parts 4 0\n") == true)
        #expect(logs.last == logs.first)
    }

    /// What a person types in their own language is the title to the letter: letters
    /// with accents, whether one character or a letter with its accent after it, a
    /// sign, an emoji, and a letter whose bytes include one that is a control code on
    /// its own, as the Cyrillic М has 0x9C. Compared scalar by scalar, as two texts
    /// that only look alike are equal to Swift.
    @Test(.enabled(if: !shells.isEmpty, RealShell.noShell), arguments: shells)
    func titleKeepsLettersAccentsSignsAndEmoji(kind: IntegratedShell) async throws {
        let home = try ShellHome(files: Self.plainPrompt)
        let command = "cat; : Москва zażółć ✓ 🙂 za\u{7A}\u{307}o\u{301}łc\u{301}"

        try await ShellOnAPty.run(try Self.shell(kind), in: home) { shell in
            shell.type(command)

            await shell.waitForTitles(2)

            shell.endInput()

            await shell.waitForTitle("")

            #expect(shell.titlesThatSaySomething.map { Array($0.unicodeScalars) } == [Array(command.unicodeScalars)])
        }
    }

    /// A program that came back with its arguments was typed behind `command`, which
    /// is no part of its name: the title leaves it out, so that a narrow tab reads the
    /// program. An option of `command` itself after it is the person's own line, and
    /// stays as it is.
    @Test(.enabled(if: !shells.isEmpty, RealShell.noShell), arguments: shells)
    func commandInFrontOfAProgramIsLeftOutOfTheTitle(kind: IntegratedShell) async throws {
        let home = try ShellHome(files: Self.plainPrompt)

        try await ShellOnAPty.run(try Self.shell(kind), in: home) { shell in
            for (typed, title) in [("command cat -u", "cat -u"), ("  command cat", "cat"), ("command -p cat", "command -p cat")] {
                shell.type(typed)

                await shell.waitForTitle(title)

                shell.endInput()

                await shell.waitForTitle("")
            }

            #expect(shell.titlesThatSaySomething == ["cat -u", "cat", "command -p cat"])
        }
    }

    /// A separator of words of the person's own that is a letter of our names, or no
    /// blank, changes nothing: no part of either script is split into words or joined
    /// from them by it.
    @Test(.enabled(if: !shells.isEmpty, RealShell.noShell), arguments: shells)
    func titlesAreSetWhateverSeparatesThePersonsWords(kind: IntegratedShell) async throws {
        let home = try ShellHome(files: [".zshrc": "PS1='%# '\nIFS=_\n", ".bash_profile": "PS1='> '\nIFS=_\n"])

        try await ShellOnAPty.run(try Self.shell(kind), in: home) { shell in
            shell.type("cat")

            await shell.waitForTitle("cat")

            shell.endInput()

            await shell.waitForTitle("")

            #expect(shell.titles == ["", "cat", ""])
        }
    }

    /// A login shell's `logout` ends it, as in a shell started plainly.
    @Test(.enabled(if: !shells.isEmpty, RealShell.noShell), arguments: shells)
    func loginShellEndsAtLogout(kind: IntegratedShell) async throws {
        let home = try ShellHome(files: Self.plainPrompt)

        try await ShellOnAPty.run(try Self.shell(kind), in: home) { shell in
            shell.type("logout")

            await shell.waitForItsEnd()

            #expect(shell.seen.exit == .some(0))
            #expect(shell.title == "logout")
        }
    }

    /// The whole way of a session's shell: a holder that was handed the folder writes
    /// the scripts under it and starts the account's shell with them, on a machine
    /// the test makes up around the real shell.
    @Test(.enabled(if: !shells.isEmpty, RealShell.noShell), arguments: shells)
    func shellAHolderStartsSetsItsTitles(kind: IntegratedShell) async throws {
        let shell = try Self.shell(kind)
        let home = try ShellHome(files: Self.plainPrompt)

        let machine = HostMachine(
            environment: ["HOME": home.path, "PATH": "/usr/bin:/bin", "LANG": "en_US.UTF-8", "ZUTTO_BASH_ENV": "stale"],
            account: HostAccount(name: "tester", home: home.path, shell: shell.path),
            canRun: { $0 == shell.path }
        )

        let holder = HolderShell(directory: home.path, integration: home.path + "/a catalog/shell-integration")
        let start = await holder.start(on: machine, version: "0.6")

        #expect(start.executable == shell.path)

        try await ShellOnAPty.run(start) { shell in
            shell.type("cat")

            await shell.waitForTitle("cat")

            shell.endInput()

            await shell.waitForTitle("")

            shell.type("env > $HOME/said; exit")

            await shell.waitForItsEnd()

            let names = Set(home.text(of: "said").split(separator: "\n").map { String($0.prefix { $0 != "=" }) })

            #expect(shell.titlesThatSaySomething.first == "cat")
            #expect(names.contains("TERM_PROGRAM"))
            #expect(!names.contains { $0.hasPrefix("ZUTTO_") })
            #expect(names.isDisjoint(with: ["ZDOTDIR", "ENV", "POSIXLY_CORRECT", "HISTFILE"]))
        }
    }

    // MARK: zsh

    /// The terminal reads a title as UTF-8 whatever the shell's own locale is, so a
    /// zsh in a locale that knows ASCII alone still shows what was typed, whole.
    @Test(.enabled(if: RealShell.zsh != nil, RealShell.noZsh))
    func zshInALocaleWithoutLettersBeyondASCIIStillShowsThem() async throws {
        let zsh = try #require(RealShell.zsh)
        let home = try ShellHome(files: Self.plainPrompt)
        let command = "cat; : zażółć ✓ 🙂"

        try await ShellOnAPty.run(zsh, in: home, own: ["LANG": "C", "LC_ALL": "C"]) { shell in
            shell.type(command)

            await shell.waitForTitles(2)

            shell.endInput()

            await shell.waitForTitle("")

            shell.type("echo \"[${LC_ALL-unset}]\" > $HOME/locale")

            await waitUntil(timeout: ShellOnAPty.patience) { !home.text(of: "locale").isEmpty }

            #expect(shell.titlesThatSaySomething.first.map { Array($0.unicodeScalars) } == Array(command.unicodeScalars))
            #expect(home.text(of: "locale") == "[C]\n")
        }
    }

    /// A line the history is told to leave out, by the space before it, may be a
    /// secret: it is no title. Typed without the option, it is one.
    @Test(.enabled(if: RealShell.zsh != nil, RealShell.noZsh))
    func zshShowsNoLineTheHistoryLeavesOut() async throws {
        let zsh = try #require(RealShell.zsh)
        let home = try ShellHome(files: [".zshrc": "PS1='%# '\nsetopt hist_ignore_space\n"])

        try await ShellOnAPty.run(zsh, in: home) { shell in
            shell.type(" sleep 0.2")

            await shell.waitForTitles(2)

            #expect(shell.titles == ["", ""])

            for command in ["unsetopt hist_ignore_space; cat", " cat"] {
                shell.type(command)

                await shell.waitForTitles(shell.titles.count + 1)

                shell.endInput()

                await shell.waitForTitle("")
            }

            #expect(shell.titlesThatSaySomething == ["unsetopt hist_ignore_space; cat", "cat"])
        }
    }

    /// Aliases of the words the script uses, and options under which plain zsh code
    /// reads differently, all from the person's `.zshenv`, which is read before the
    /// script defines anything.
    @Test(.enabled(if: RealShell.zsh != nil, RealShell.noZsh))
    func zshSetsItsTitlesWhateverThePersonsFilesDoToTheLanguage() async throws {
        let zsh = try #require(RealShell.zsh)

        let home = try ShellHome(files: [
            ".zshenv": """
            alias print='echo aliased'
            alias builtin='echo aliased'
            alias local='echo aliased'
            alias emulate='echo aliased'
            alias -g zsh='aliased'
            setopt ksh_arrays sh_word_split no_unset ignore_braces err_return

            """,
            ".zshrc": "PS1='%# '\n",
        ])

        try await ShellOnAPty.run(zsh, in: home) { shell in
            #expect(!shell.seen.printed.contains("parse error"))

            shell.type("cat")

            await shell.waitForTitle("cat")

            shell.endInput()

            await shell.waitForTitle("")

            #expect(shell.titles == ["", "cat", ""])
            #expect(!shell.seen.printed.contains("aliased"))
        }
    }

    /// A home folder with none of zsh's startup files, where zsh offers a new person
    /// its setup on a system that has it (a Mac has not): the shell starts, shows
    /// nothing of ours, and sets its titles.
    @Test(.enabled(if: RealShell.zsh != nil, RealShell.noZsh))
    func zshWithoutAnyStartupFileOfThePersonsSetsItsTitles() async throws {
        let zsh = try #require(RealShell.zsh)
        let home = try ShellHome()

        try await ShellOnAPty.run(zsh, in: home) { shell in
            shell.type("cat")

            await shell.waitForTitle("cat")

            shell.endInput()

            await shell.waitForTitle("")

            #expect(shell.titles == ["", "cat", ""])
            #expect(!shell.seen.printed.contains("zutto"))
            #expect(!shell.seen.printed.contains("failed to load module"))
        }
    }

    /// Lists of what runs before a prompt and a command that the person made
    /// unchangeable are left as they are: no title, and no complaint either.
    @Test(.enabled(if: RealShell.zsh != nil, RealShell.noZsh))
    func zshLeavesListsThatMayNotBeChangedAlone() async throws {
        let zsh = try #require(RealShell.zsh)

        let home = try ShellHome(files: [
            ".zshrc": "PS1='%# '\ntypeset -gar preexec_functions\nreadonly precmd_functions\n",
        ])

        try await ShellOnAPty.run(zsh, in: home, integrated: true, waitsForATitle: false) { shell in
            shell.type("sleep 0.1; echo done > $HOME/done")

            await waitUntil(timeout: ShellOnAPty.patience) { !home.text(of: "done").isEmpty }

            shell.type("whence -w _zutto_precmd _zutto_title _zutto_preexec _zutto_first_prompt > $HOME/left; exit 0")

            await shell.waitForItsEnd()

            #expect(shell.titles.isEmpty)
            #expect(!shell.seen.printed.contains("read-only"))
            #expect(!home.text(of: "left").contains("function"))
        }
    }

    /// Once the person's own setup took our part out of what runs before the prompt,
    /// no command's title is set that nothing would take back.
    @Test(.enabled(if: RealShell.zsh != nil, RealShell.noZsh))
    func zshSetsNoTitleOnceItsPromptHookIsGone() async throws {
        let zsh = try #require(RealShell.zsh)
        let home = try ShellHome(files: Self.plainPrompt)

        try await ShellOnAPty.run(zsh, in: home) { shell in
            shell.type("precmd_functions=(); cat")

            await shell.waitForTitle("precmd_functions=(); cat")

            shell.endInput()
            shell.type("sleep 0.1; echo done > $HOME/done")

            await waitUntil(timeout: ShellOnAPty.patience) { !home.text(of: "done").isEmpty }

            #expect(shell.titles == ["", "precmd_functions=(); cat"])
        }
    }

    // MARK: bash

    /// bash has what runs before the prompt as a list from 5.1 on, and there the
    /// person's own code reads the status of each part of a pipeline (above). Where
    /// it is a text, ours is in front of theirs in it, and theirs reads how the
    /// command ended but, of its parts, that one number alone. The next command
    /// reads all of them, as ever.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles))
    func bashHandsATextBeforeThePromptTheStatusAndTheNextCommandEveryPart() async throws {
        let bash = try #require(RealShell.bashWithTitles)

        let home = try ShellHome(files: [
            ".bash_profile": #"""
            PS1='> '
            unset PROMPT_COMMAND
            PROMPT_COMMAND='echo "status $? parts ${PIPESTATUS[*]}" >> "$HOME/status.log"'

            """#,
        ])

        try await ShellOnAPty.run(bash, in: home) { shell in
            shell.type("false | true | (exit 3)")
            shell.type(#"echo "next ${PIPESTATUS[*]}" >> "$HOME/status.log""#)
            shell.type("exit 0")

            await shell.waitForItsEnd()

            #expect(home.text(of: "status.log") == "status 0 parts 0\nstatus 3 parts 3\nnext 1 0 3\nstatus 0 parts 0\n")
        }
    }

    /// A startup file that leaves `set -e` on and ends with a status that is not 0,
    /// from a command `-e` lets pass, does not end the shell, as it does not in bash,
    /// and neither does what runs before the prompt: the shell is at its prompt with
    /// `-e` on and that status, as a plain one.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles))
    func bashWithAProfileThatLeavesErrorsFatalStartsAsAPlainOne() async throws {
        let bash = try #require(RealShell.bashWithTitles)
        var said: [String] = []

        for integrated in [false, true] {
            let home = try ShellHome(files: [".bash_profile": "PS1='> '\nset -e\n! true\n"])

            try await ShellOnAPty.run(bash, in: home, integrated: integrated) { shell in
                shell.type(#"echo "first $? $-" > "$HOME/said""#)
                shell.type(#"echo "then $?" >> "$HOME/said""#)
                shell.type("exit 0")

                await shell.waitForItsEnd()

                said.append(home.text(of: "said"))
            }
        }

        #expect(said.first?.hasPrefix("first 1 e") == true)
        #expect(said.first?.hasSuffix("\nthen 0\n") == true)
        #expect(said.last == said.first)
    }

    /// Where the script is kinder than bash: a command that fails inside a profile
    /// after the profile switched `-e` on ends a plain shell while it starts, and
    /// not one with its script, which reads the profile where `-e` does not count.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles))
    func bashStartsWhereAProfileFailsAfterItMadeErrorsFatal() async throws {
        let bash = try #require(RealShell.bashWithTitles)
        let home = try ShellHome(files: [".bash_profile": "PS1='> '\nset -e\nfalse\necho read-on > \"$HOME/read-on\"\n"])

        try await ShellOnAPty.run(bash, in: home) { shell in
            shell.type("cat")

            await shell.waitForTitle("cat")

            shell.endInput()

            await shell.waitForTitle("")

            #expect(shell.titles == ["", "cat", ""])
            #expect(home.text(of: "read-on") == "read-on\n")
        }
    }

    /// What of the person's keeps the script from its work leaves the shell without
    /// a command's title, and without a word of complaint: what runs before the
    /// prompt or what is shown before a command made read-only, a read-only way of
    /// writing the history's times, prompts that expand nothing, and no history.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles), arguments: [
        "readonly PROMPT_COMMAND",
        "readonly PS0",
        "readonly HISTTIMEFORMAT='%F %T '",
        "shopt -u promptvars",
        "set +o history",
    ])
    func bashSetsNoTitleWhereThePersonsSetupLeavesNoRoomForIt(line: String) async throws {
        let bash = try #require(RealShell.bashWithTitles)
        let home = try ShellHome(files: [".bash_profile": "PS1='> '\n\(line)\n"])

        try await ShellOnAPty.run(bash, in: home, waitsForATitle: false) { shell in
            shell.type("sleep 0.2; echo done > $HOME/done")

            await waitUntil(timeout: ShellOnAPty.patience) { !home.text(of: "done").isEmpty }

            shell.type("exit 0")

            await shell.waitForItsEnd()

            #expect(shell.titlesThatSaySomething.isEmpty)
            #expect(!shell.seen.printed.contains("readonly"))
            #expect(!shell.seen.printed.contains("__zutto"))
            #expect(shell.seen.exit == .some(0))
        }
    }

    /// A profile that makes unset variables errors, and a list of commands before the
    /// prompt, each of which sees how the command before it ended.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles))
    func bashSetsItsTitlesInAStrictProfileWithAListBeforeThePrompt() async throws {
        let bash = try #require(RealShell.bashWithTitles)

        let home = try ShellHome(files: [
            ".bash_profile": #"""
            set -u
            PS1='> '
            PROMPT_COMMAND=('echo "first $?" >> "$HOME/status.log"' 'echo "second $?" >> "$HOME/status.log"')

            """#,
        ])

        try await ShellOnAPty.run(bash, in: home) { shell in
            shell.type("cat; false")

            await shell.waitForTitle("cat; false")

            shell.endInput()

            await shell.waitForTitle("")

            // Ours is the first of what runs before the prompt: the rest follows it.
            await waitUntil(timeout: ShellOnAPty.patience) { home.text(of: "status.log").hasSuffix("second 1\n") }

            #expect(shell.titles == ["", "cat; false", ""])
            #expect(home.text(of: "status.log") == "first 0\nsecond 0\nfirst 1\nsecond 1\n")
            #expect(!shell.seen.printed.contains("unbound variable"))
        }
    }

    /// The command is read from the history, so a line the history leaves out is
    /// never shown: the title is then the line before it. A repeated command keeps
    /// its title, also where the history leaves a line out that repeats the one
    /// before.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles), arguments: ["ignorespace", "ignoreboth", "ignoredups"])
    func bashShowsTheLineBeforeForALineTheHistoryLeavesOut(setting: String) async throws {
        let bash = try #require(RealShell.bashWithTitles)
        let home = try ShellHome(files: [".bash_profile": "PS1='> '\nHISTCONTROL=\(setting)\n"])

        try await ShellOnAPty.run(bash, in: home) { shell in
            for command in ["cat; true", "cat; true", " cat"] {
                shell.type(command)

                await shell.waitForTitles(shell.titles.count + 1)

                shell.endInput()

                await shell.waitForTitle("")
            }

            // Only where a space before a line keeps it out is the last one left out.
            let shown = setting == "ignoredups" ? "cat" : "cat; true"

            #expect(shell.titlesThatSaySomething == ["cat; true", "cat; true", shown])
        }
    }

    /// Once the person's own setup took our part out of what runs before the prompt,
    /// nothing takes a command's title back at the prompt: the one that is left goes
    /// when the next command starts, and none is set from then on.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles))
    func bashSetsNoTitleOnceItsPromptHookIsGone() async throws {
        let bash = try #require(RealShell.bashWithTitles)
        let home = try ShellHome(files: Self.plainPrompt)

        try await ShellOnAPty.run(bash, in: home) { shell in
            shell.type("PROMPT_COMMAND=; cat")

            await shell.waitForTitle("PROMPT_COMMAND=; cat")

            shell.endInput()
            shell.type("sleep 0.1; echo one > $HOME/done")

            // What a shell wrote to a file is seen before what it wrote to its
            // terminal has come all the way here: the title is waited for by itself.
            await shell.waitForTitle("")
            await waitUntil(timeout: ShellOnAPty.patience) { !home.text(of: "done").isEmpty }

            #expect(shell.titles == ["", "PROMPT_COMMAND=; cat", ""])

            shell.type("sleep 0.1; echo two > $HOME/done")

            await waitUntil(timeout: ShellOnAPty.patience) { home.text(of: "done") == "two\n" }

            #expect(shell.titles == ["", "PROMPT_COMMAND=; cat", ""])
        }
    }

    /// What runs before the prompt is often exported (`export PROMPT_COMMAND='history
    /// -a'`), and our entry goes with it into every shell started in this one. The
    /// titles stay, and in a shell inside, which has nothing else of ours, the entry
    /// says nothing and hands on how the command before ended, as if it were not
    /// there.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles))
    func bashKeepsItsTitlesWithAnExportedPromptCommandAndAShellInsideIsLeftAlone() async throws {
        let bash = try #require(RealShell.bashWithTitles)

        let home = try ShellHome(files: [
            ".bash_profile": #"""
            PS1='> '
            unset PROMPT_COMMAND
            export PROMPT_COMMAND='echo "status $?" >> "$HOME/status.log"'

            """#,
        ])

        try await ShellOnAPty.run(bash, in: home) { shell in
            shell.type("cat")

            await shell.waitForTitle("cat")

            shell.endInput()

            await shell.waitForTitle("")

            shell.type("\(bash.path) --norc --noprofile")

            // Before the shell inside is typed into: one that is over at once would
            // have its title and the next prompt's in one read, and never be told.
            await shell.waitForTitle("\(bash.path) --norc --noprofile")

            shell.type("(exit 7)")
            shell.type("echo inside > $HOME/inside; exit 0")

            await waitUntil(timeout: ShellOnAPty.patience) { !home.text(of: "inside").isEmpty }

            shell.type("cat")

            await shell.waitForTitle("cat")

            shell.endInput()

            await shell.waitForTitle("")

            #expect(shell.titlesThatSaySomething == ["cat", "\(bash.path) --norc --noprofile", "cat"])
            #expect(home.text(of: "status.log").contains("status 7\n"))
            #expect(!shell.seen.printed.contains("not found"))
            #expect(!shell.seen.printed.contains("__zutto"))
        }
    }

    /// What is shown before a command may be exported too, and both go into a shell
    /// started inside, on the same line that exports them, with a file of its own
    /// that makes unset variables errors. The shell inside has our entry and our
    /// piece and nothing else of ours, and they leave nothing of ours in it: it says
    /// nothing, runs its commands, and its own prompt code still reads how the
    /// command before ended. Out here the titles go on.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles))
    func bashHandsAStrictShellInsideItsExportedPromptsWithoutHarm() async throws {
        let bash = try #require(RealShell.bashWithTitles)

        let home = try ShellHome(files: [
            ".bash_profile": #"""
            PS1='> '
            PS0=''
            unset PROMPT_COMMAND
            PROMPT_COMMAND='echo "status $?" >> "$HOME/status.log"'

            """#,
            "strict": "set -u\nPS1='in> '\n",
        ])

        try await ShellOnAPty.run(bash, in: home) { shell in
            let inside = "export PS0 PROMPT_COMMAND; \(bash.path) --rcfile $HOME/strict"

            shell.type(inside)

            // Before the shell inside is typed into: one that is over at once would
            // have its title and the next prompt's in one read, and never be told.
            await shell.waitForTitle(inside)

            shell.type("(exit 7)")
            shell.type("echo \"[${__zutto[*]-none}]\" > $HOME/inside; exit 0")

            await waitUntil(timeout: ShellOnAPty.patience) { !home.text(of: "inside").isEmpty }

            shell.type("cat")

            await shell.waitForTitle("cat")

            shell.endInput()

            await shell.waitForTitle("")

            #expect(shell.titlesThatSaySomething == [inside, "cat"])
            #expect(home.text(of: "status.log").contains("status 7\n"))
            #expect(home.text(of: "inside") == "[none]\n")
            #expect(!shell.seen.printed.contains("unbound variable"))
            #expect(!shell.seen.printed.contains("not found"))
            // The list's name is in what was typed; a complaint would have it before a colon.
            #expect(!shell.seen.printed.contains("__zutto:"))
        }
    }

    /// Options a profile may leave on that change how a script reads: letters
    /// compared without their case, under which a list before the prompt was taken
    /// for something else, and every new function and variable exported. The titles
    /// are set, the options are as the person left them, and a program started in
    /// the shell is handed nothing of ours.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles), arguments: [
        "unset PROMPT_COMMAND\nPROMPT_COMMAND=('true')\nshopt -s nocasematch",
        "set -a",
        "set -a\nshopt -s nocasematch\nexport PROMPT_COMMAND=true",
    ])
    func bashSetsItsTitlesWhateverOptionsTheProfileLeavesOn(lines: String) async throws {
        let bash = try #require(RealShell.bashWithTitles)
        let home = try ShellHome(files: [".bash_profile": "PS1='> '\n\(lines)\n"])

        try await ShellOnAPty.run(bash, in: home) { shell in
            for _ in 1...2 {
                shell.type("cat")

                await shell.waitForTitle("cat")

                shell.endInput()

                await shell.waitForTitle("")
            }

            shell.type(#"{ shopt -p nocasematch; echo "flags $-"; env | grep -c -E "^(__zutto|ZUTTO_BASH|BASH_FUNC___zutto)"; declare -F | grep -c "fx __zutto"; } > "$HOME/said""#)
            shell.type("exit 0")

            await shell.waitForItsEnd()

            let said = home.text(of: "said").split(separator: "\n").map(String.init)

            #expect(shell.titlesThatSaySomething.prefix(2) == ["cat", "cat"])
            #expect(said.first == (lines.contains("nocasematch") ? "shopt -s nocasematch" : "shopt -u nocasematch"))
            #expect(said.dropFirst().first?.dropFirst("flags ".count).contains("a") == lines.contains("set -a"))
            #expect(said.suffix(2) == ["0", "0"])
        }
    }

    /// An entry of the history can be as long as a pasted file. The title is made
    /// from its first line at once: a shell with its script takes about as long over
    /// such a paste as a plain one, and not seconds more before the command starts.
    /// Both are timed here, so that a busy machine is slow for both.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles))
    func bashIsNotHeldUpByAnEntryOfTheHistoryAsLongAsAFile() async throws {
        let bash = try #require(RealShell.bashWithTitles)
        let line = "a line of the here-document that is pasted, about eighty bytes long, 0123456789\r"
        let pasted = "cat <<'END' > /dev/null\r" + String(repeating: line, count: 300 * 1024 / line.utf8.count) + "END"
        var took: [Duration] = []

        for integrated in [false, true] {
            let home = try ShellHome(files: Self.plainPrompt)

            try await ShellOnAPty.run(bash, in: home, integrated: integrated) { shell in
                let started = ContinuousClock.now

                shell.type(pasted)
                shell.type("echo done > $HOME/done")

                await waitUntil(timeout: .seconds(180)) { !home.text(of: "done").isEmpty }

                took.append(ContinuousClock.now - started)

                #expect(home.text(of: "done") == "done\n")

                if integrated {
                    // The title comes the long way, through the terminal: later than the file.
                    await waitUntil(timeout: ShellOnAPty.patience) { !shell.titlesThatSaySomething.isEmpty }

                    #expect(shell.titlesThatSaySomething.first == "cat <<'END' > /dev/null")
                }
            }
        }

        let plain = try #require(took.first)
        let integrated = try #require(took.last)

        #expect(integrated < plain * 3 + .seconds(3), "plain \(plain), with the script \(integrated)")
    }

    /// bash writes its history where it does outside POSIX mode, in which it was
    /// started to read the script.
    @Test(.enabled(if: RealShell.bashWithTitles != nil, RealShell.noBashWithTitles))
    func bashKeepsItsHistoryWhereItAlwaysDid() async throws {
        let bash = try #require(RealShell.bashWithTitles)
        let home = try ShellHome(files: Self.plainPrompt)

        try await ShellOnAPty.run(bash, in: home) { shell in
            shell.type("true one")
            shell.type("exit")

            await shell.waitForItsEnd()

            #expect(home.text(of: ".bash_history") == "true one\nexit\n")
            #expect(home.text(of: ".sh_history").isEmpty)
        }
    }
}
