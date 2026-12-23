//
//  ShellIntegrationShellsTests.swift
//  ZuttoTests
//

import Foundation
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The scripts of the shell integration read by real shells, each test only where its
/// shell is installed (`RealShell`), in a home folder of its own (`ShellHome`).
///
/// What matters most is that the person's shell is as it was: a shell started with
/// its script is asked the same of itself as one started plainly, and the two answers
/// are compared whole. Then come the titles, with the shell on a pty.
@MainActor
struct ShellIntegrationShellsTests {
    // MARK: What a shell is asked of itself

    /// What bash says of itself: its options, what it exports, its aliases, flags,
    /// traps and functions, and every variable with its kind and its value, but for
    /// ours, for those that are another in every shell by their nature (its process,
    /// the time, the line it is at, a random number, the command that asks), and for
    /// what runs before its prompt, which comes last without our part of it, each
    /// line after whether it is one of a list (`a`) or a text. Three that a shell
    /// often has none of are asked by name, to say so.
    private static let bashProbe = #"""
    shopt -p; set -o
    declare -p ENV POSIXLY_CORRECT BASH_ENV 2>&1
    export -p; alias; echo "flags $-"; trap -p
    declare -F | grep -v __zutto_
    declare -p | grep -v -E '^declare -[^ ]+ (__zutto[a-z_]*|PROMPT_COMMAND|PS0|_|BASHPID|BASH_COMMAND|RANDOM|SRANDOM|SECONDS|EPOCHSECONDS|EPOCHREALTIME|LINENO|BASH_LINENO|BASH_ARGC|BASH_ARGV|BASH_SOURCE|FUNCNAME|HISTCMD|PIPESTATUS|BASH_SUBSHELL)(=|$)'
    echo "what runs before the prompt"
    kind=$(declare -p PROMPT_COMMAND 2>/dev/null); kind=${kind#declare -}; kind=${kind%% *}
    for part in "${PROMPT_COMMAND[@]-}"; do
      part=${part#'command eval "${__zutto[4]-(exit \$?)}" && ((1))'}; part=${part#'; '}
      [[ -n $part ]] && printf '%s %s\n' "$kind" "$part"
    done
    true
    """#

    /// What zsh says of itself: its options, set and unset, its aliases, what it
    /// exports, the variables zsh itself goes by that a setup changes (history,
    /// prompts, folder, search paths, how it splits and edits), every variable of the
    /// person's or the environment's with its kind and its value, the names of its
    /// functions and of all its variables, what runs before a prompt and a command,
    /// all but ours, its traps and its modules. The two lists of what runs before a
    /// prompt and a command are compared by what is in them: with our functions a
    /// shell always has them, and a plain one only when something of the person's
    /// made them. Written so that no option or alias of the home folder under test
    /// changes what it asks.
    private static let zshProbe = #"""
    'builtin' 'setopt'; 'builtin' 'echo' 'unset'; 'builtin' 'unsetopt'
    'builtin' 'alias' '-L'; 'builtin' 'export' '-p'
    'builtin' 'typeset' '-p' 'HISTFILE' 'HISTSIZE' 'SAVEHIST' 'PS1' 'PS2' 'PS4' 'ZDOTDIR' 'IFS' 'WORDCHARS' 'NULLCMD' 'READNULLCMD' 'fpath' 'path' 'cdpath' 'module_path' 2>&1 || 'builtin' 'true'
    'builtin' 'emulate' 'zsh' '-o' 'no_aliases' '-c' 'for name in ${(ok)parameters}; do if [[ $name != (name|precmd_functions|preexec_functions) && ${parameters[$name]} != *special* ]]; then typeset -p $name; fi; done; unset name; print -l functions ${(ok)functions:#_zutto_*} prompt ${precmd_functions:#_zutto_*} command ${preexec_functions:#_zutto_*} parameters ${${(ok)parameters}:#(precmd|preexec)_functions}; trap; zmodload'
    """#

    /// A shell's answer, and the startup files it read on the way, in order, as each
    /// file of the home folders below writes its name down.
    private struct Answer: Equatable {
        var said: String
        var read: String

        /// What the shell wrote to standard error on the way.
        var complaints: String
    }

    /// Starts a login shell that takes its commands from its command line and reads
    /// its startup files as one a person sits at, and asks it the probe.
    private static func answer(
        of shell: RealShell,
        in home: ShellHome,
        integrated: Bool,
        own: [String: String] = [:]
    ) async throws -> Answer {
        let probe = shell.kind == .zsh ? zshProbe : bashProbe

        home.remove("read.log")

        let run = try await ToolRun.result(
            of: shell.path,
            arguments: ["-l", "-i", "-c", probe],
            environment: home.variables(for: shell, integrated: integrated, own: own)
        )

        #expect(run.status == 0, "\(String(decoding: run.errors, as: UTF8.self))")

        return Answer(
            said: String(decoding: run.output, as: UTF8.self),
            read: home.text(of: "read.log"),
            complaints: String(decoding: run.errors, as: UTF8.self)
        )
    }

    /// Compares the two answers line by line, so that a failure names the lines.
    private static func expectTheSame(_ integrated: Answer, as plain: Answer) {
        let ours = integrated.said.split(separator: "\n", omittingEmptySubsequences: false)
        let theirs = plain.said.split(separator: "\n", omittingEmptySubsequences: false)

        #expect(ours.count > 100)
        #expect(ours.filter { !theirs.contains($0) } == [])
        #expect(theirs.filter { !ours.contains($0) } == [])
        #expect(integrated.said == plain.said)
        #expect(integrated.read == plain.read)
    }

    // MARK: bash

    /// The home folders bash is compared in: none of its own files; a profile that
    /// reads `.bashrc` as a distribution's does, with a title in its prompt, a history
    /// of its own, aliases, a function, a trap and a command before the prompt; and
    /// one with unset variables as errors, a list of commands before the prompt, and
    /// two startup files bash passes over for the first.
    private static let bashHomes: [[String: String]] = [
        [:],
        [
            ".profile": """
            echo profile >> "$HOME/read.log"
            [ -n "$BASH_VERSION" ] && . "$HOME/.bashrc"
            export EDITOR=vi

            """,
            ".bashrc": #"""
            echo bashrc >> "$HOME/read.log"
            case $- in *i*) ;; *) return ;; esac
            HISTCONTROL=ignoreboth
            HISTSIZE=1000
            HISTFILE="$HOME/.history of mine"
            shopt -s histappend checkwinsize globstar
            set -o noclobber
            PS1='\[\e]0;mine: \w\a\]\$ '
            PROMPT_COMMAND='history -a'
            alias ll='ls -l'
            greet() { echo hello; }
            trap 'true' USR1

            """#,
            ".bash_logout": "echo logout >> \"$HOME/read.log\"\n",
        ],
        [
            ".bash_profile": """
            echo bash_profile >> "$HOME/read.log"
            set -u
            PROMPT_COMMAND=('true one' 'true two')
            PS1='> '

            """,
            ".bash_login": "echo bash_login >> \"$HOME/read.log\"\n",
            ".profile": "echo profile >> \"$HOME/read.log\"\n",
            ".bashrc": "echo bashrc >> \"$HOME/read.log\"\n",
        ],
    ]

    @Test(.enabled(if: RealShell.bash != nil, RealShell.noBash), arguments: bashHomes.indices)
    func bashStartedWithItsScriptIsAsOneStartedPlainly(home: Int) async throws {
        let bash = try #require(RealShell.bash)
        let home = try ShellHome(files: Self.bashHomes[home])

        let plain = try await Self.answer(of: bash, in: home, integrated: false)
        let integrated = try await Self.answer(of: bash, in: home, integrated: true)

        Self.expectTheSame(integrated, as: plain)
    }

    /// A file the person names in `ENV`, which bash outside POSIX mode never reads,
    /// and a history file they name in the environment: both are as they were, and
    /// exported as they were.
    @Test(.enabled(if: RealShell.bash != nil, RealShell.noBash))
    func bashKeepsWhatThePersonHasInTheEnvironment() async throws {
        let bash = try #require(RealShell.bash)
        let home = try ShellHome(files: [".shrc": "echo shrc >> \"$HOME/read.log\"\n"])
        let own = ["ENV": home.path + "/.shrc", "HISTFILE": home.path + "/.my history"]

        let plain = try await Self.answer(of: bash, in: home, integrated: false, own: own)
        let integrated = try await Self.answer(of: bash, in: home, integrated: true, own: own)

        Self.expectTheSame(integrated, as: plain)

        #expect(integrated.said.contains("declare -x ENV=\"\(home.path)/.shrc\""))
        #expect(integrated.said.contains("declare -x HISTFILE=\"\(home.path)/.my history\""))
        #expect(!integrated.read.contains("shrc"))
    }

    /// A startup file that is there and cannot be read: bash says so and looks no
    /// further, and so does a bash with its script.
    @Test(.enabled(if: RealShell.bash != nil, RealShell.noBash))
    func bashStopsAtAStartupFileItCannotRead() async throws {
        let bash = try #require(RealShell.bash)

        let home = try ShellHome(files: [
            ".bash_profile": "echo bash_profile >> \"$HOME/read.log\"\n",
            ".profile": "echo profile >> \"$HOME/read.log\"\n",
        ])

        try home.makeUnreadable(".bash_profile")

        let plain = try await Self.answer(of: bash, in: home, integrated: false)
        let integrated = try await Self.answer(of: bash, in: home, integrated: true)

        Self.expectTheSame(integrated, as: plain)

        #expect(integrated.read.isEmpty)
        #expect(integrated.complaints == plain.complaints)
        #expect(integrated.complaints.contains(".bash_profile"))
    }

    @Test(.enabled(if: RealShell.bash != nil, RealShell.noBash))
    func bashTakesItsScript() async throws {
        let bash = try #require(RealShell.bash)
        let home = try ShellHome()
        let run = try await ToolRun.result(of: bash.path, arguments: ["-n", ShellIntegration.file(of: .bash, in: home.scripts)])

        #expect(run.status == 0)
        #expect(run.errors.isEmpty)
    }

    // MARK: zsh

    /// The home folders zsh is compared in: a prompt alone; a `.zshenv` that names
    /// another folder for the other startup files and makes aliases of the words the
    /// script uses, with options, a history, hooks, variables of its own and a
    /// `.zshrc` in the home folder that zsh must pass over; one whose `.zshenv` sets
    /// options under which plain zsh code reads differently, braces that close only
    /// at the start of a command among them, and has a file or a function end where
    /// a command fails; and one with no startup file at all, where zsh offers a new
    /// person its setup, if the system has that.
    private static let zshHomes: [[String: String]] = [
        [".zshrc": "PS1='%# '\n"],
        [
            ".zshenv": """
            echo zshenv >> $HOME/read.log
            export ZDOTDIR=$HOME/.config/zsh
            alias print='echo aliased'
            alias builtin='echo aliased'
            alias local='echo aliased'
            alias -g zsh='aliased'

            """,
            ".zshrc": "echo passed-over >> $HOME/read.log\n",
            ".config/zsh/.zprofile": "echo zprofile >> $HOME/read.log\n",
            ".config/zsh/.zshrc": #"""
            echo zshrc >> $HOME/read.log
            setopt hist_ignore_space extended_glob auto_cd
            HISTFILE=$ZDOTDIR/.history
            HISTSIZE=100
            SAVEHIST=100
            typeset -g mine="a value of mine"
            typeset -ga listed
            listed=(one "two words")
            typeset -gr fixed=for-good
            export EDITOR=vi
            autoload -Uz add-zsh-hook
            my_precmd() { true }
            my_preexec() { true }
            add-zsh-hook precmd my_precmd
            add-zsh-hook preexec my_preexec
            PS1='%# '
            TRAPUSR1() { true }

            """#,
            ".config/zsh/.zlogin": "echo zlogin >> $HOME/read.log\n",
        ],
        [
            ".zshenv": "echo zshenv >> $HOME/read.log\nsetopt ksh_arrays sh_word_split no_unset ignore_braces err_return\n",
            ".zshrc": "echo zshrc >> $HOME/read.log\nPS1='%# '\n",
        ],
        [:],
    ]

    @Test(.enabled(if: RealShell.zsh != nil, RealShell.noZsh), arguments: zshHomes.indices)
    func zshStartedWithItsScriptIsAsOneStartedPlainly(home: Int) async throws {
        let zsh = try #require(RealShell.zsh)
        let home = try ShellHome(files: Self.zshHomes[home])

        let plain = try await Self.answer(of: zsh, in: home, integrated: false)
        let integrated = try await Self.answer(of: zsh, in: home, integrated: true)

        Self.expectTheSame(integrated, as: plain)
    }

    /// A folder for its startup files that the person names in the environment: zsh
    /// reads them there, and the folder is exported as it was.
    @Test(.enabled(if: RealShell.zsh != nil, RealShell.noZsh))
    func zshKeepsTheFolderThePersonHasInTheEnvironment() async throws {
        let zsh = try #require(RealShell.zsh)

        let home = try ShellHome(files: [
            ".zshenv": "echo passed-over >> $HOME/read.log\n",
            "dots/.zshenv": "echo zshenv >> $HOME/read.log\n",
            "dots/.zshrc": "echo zshrc >> $HOME/read.log\nPS1='%# '\n",
        ])

        let own = ["ZDOTDIR": home.path + "/dots"]

        let plain = try await Self.answer(of: zsh, in: home, integrated: false, own: own)
        let integrated = try await Self.answer(of: zsh, in: home, integrated: true, own: own)

        Self.expectTheSame(integrated, as: plain)

        #expect(integrated.read == "zshenv\nzshrc\n")
        #expect(integrated.said.contains("export ZDOTDIR=\(home.path)/dots"))
    }

    @Test(.enabled(if: RealShell.zsh != nil, RealShell.noZsh))
    func zshTakesItsScript() async throws {
        let zsh = try #require(RealShell.zsh)
        let home = try ShellHome()
        let run = try await ToolRun.result(of: zsh.path, arguments: ["-n", ShellIntegration.file(of: .zsh, in: home.scripts)])

        #expect(run.status == 0)
        #expect(run.errors.isEmpty)
    }

    // MARK: What a program started in the shell finds

    /// Nothing of the integration is in the environment of a program the shell
    /// starts, so a shell started in the shell is a plain one.
    @Test(.enabled(if: RealShell.zsh != nil || RealShell.bash != nil, RealShell.noShell), arguments: [RealShell.zsh, RealShell.bash].compactMap { $0?.kind })
    func programStartedInTheShellFindsNothingOfTheIntegration(kind: IntegratedShell) async throws {
        let shell = try #require(kind == .zsh ? RealShell.zsh : RealShell.bash)
        let home = try ShellHome(files: [".zshrc": "PS1='%# '\n"])

        let run = try await ToolRun.result(
            of: shell.path,
            arguments: ["-l", "-i", "-c", "/usr/bin/env"],
            environment: home.variables(for: shell, integrated: true)
        )

        let names = Set(String(decoding: run.output, as: UTF8.self).split(separator: "\n").map { String($0.prefix { $0 != "=" }) })

        #expect(names.contains("HOME"))
        #expect(!names.contains { $0.hasPrefix("ZUTTO_") })
        #expect(names.isDisjoint(with: ["ZDOTDIR", "ENV", "POSIXLY_CORRECT", "HISTFILE"]))
    }
}
