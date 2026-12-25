//
//  ListedProgram.swift
//  Zutto
//

import Foundation

/// A program the person listed to come back with its tab
/// (`CatalogSettings.restorePrograms`), as Zutto Agent tells it apart, keeps what it
/// was started with and brings it back: by what the system says of the process in
/// front of a session, its arguments, and never by what was typed. An alias or a
/// function is resolved there already, every shell is alike, and nothing a terminal
/// shows can plant a command.
///
/// ```
/// lazygit                     is lazygit   typed: lazygit
/// /opt/homebrew/bin/lazygit   is lazygit   typed: /opt/homebrew/bin/lazygit
/// lazygit --path 'my repo'    is lazygit   typed: command lazygit --path 'my repo'
/// python3 tui.py 'two words'  is tui.py    typed: command python3 tui.py 'two words'
/// /bin/bash ./wrapper.sh      is wrapper.sh  typed: ./wrapper.sh, while it can be run
/// bash ./wrapper.sh           is wrapper.sh  typed: command bash ./wrapper.sh
/// vim lazygit                 is none
/// ```
///
/// What is lost that way: variables set in front of the command, what a function
/// does after its program ended, a program that rewrites its arguments (`npm run`),
/// and one of another user (`sudo`, `top` on a Mac), whose arguments the system does
/// not say.
public nonisolated enum ListedProgram {
    /// The most arguments a program is kept with, its own name among them, and the
    /// most bytes of the line that starts it again: a terminal whose shell does not
    /// read yet keeps 1024 bytes of what is typed into it, the line's end among them.
    public static let mostArguments = 64
    public static let mostLineBytes = 1000

    /// The programs that run a script, which is then the program the person means:
    /// each also with a version after its name, as `python3.12`.
    static let interpreters: Set = ["python", "node", "nodejs", "ruby", "perl", "sh", "bash", "zsh", "dash", "ksh", "fish"]

    /// The listed program that arguments start, or `nil` for none: the last part of
    /// the first argument, or, when that is an interpreter, the last part of the
    /// script it runs, the argument after it, unless that is an option. A program
    /// named further on is an argument of another program, and counts for nothing.
    public static func name(in arguments: [String], among programs: [String]) -> String? {
        guard let first = arguments.first else {
            return nil
        }

        let program = lastPart(of: first)

        if programs.contains(program) {
            return program
        }

        guard arguments.count > 1, !arguments[1].hasPrefix("-"), interpreters.contains(withoutVersion(program)) else {
            return nil
        }

        let script = lastPart(of: arguments[1])

        return programs.contains(script) ? script : nil
    }

    /// The arguments of a listed program as they are kept, all of them or `nil`,
    /// never cut: `nil` for a program that is not listed, for more arguments than are
    /// kept, for ones whose line would be longer than a line may be, and for an
    /// argument that cannot be typed into every shell as it is: one with a control
    /// character, with what the system put where it could not read UTF-8 (U+FFFD),
    /// or with a backslash, which fish reads inside quotes where zsh and bash do not.
    public static func kept(_ arguments: [String], among programs: [String]) -> [String]? {
        guard name(in: arguments, among: programs) != nil, arguments.count <= mostArguments, arguments.allSatisfy(canBeTyped) else {
            return nil
        }

        // All of them make the longest line they are typed as.
        guard typed(arguments).utf8.count <= mostLineBytes else {
            return nil
        }

        return arguments
    }

    /// The line that starts a program again with the arguments it had, typed into
    /// a new shell of its session, zsh, bash or fish, or `nil` when the program is
    /// not listed any more, or its arguments are none that are kept.
    ///
    /// A program without arguments is typed as it was started, so that a function
    /// or an alias the person has for it applies again. One with arguments has
    /// `command` in front, which passes over both: they made these arguments, and
    /// would add theirs a second time. An argument is in single quotes wherever a
    /// shell would read it as more than itself.
    ///
    /// A script that an interpreter runs is typed by itself, without the
    /// interpreter, when the system said the interpreter with its whole path, the
    /// arguments say where the script is, with a `/`, and it can be run: its first
    /// line then chooses the interpreter again. That is how the system starts a
    /// script that was run by itself, and how a Mac says its python, with a path
    /// that an update takes away. Otherwise the interpreter is typed as the system
    /// said it: one the person chose, as in `bash ./wrapper.sh`, stays.
    ///
    /// - Parameter canRun: Whether the script the arguments name, handed over as they
    ///   say it, is a file that can be run by itself now, one with a `#!` line:
    ///   whoever knows the folder the new shell starts in says, as it may be said
    ///   from there.
    public static func line(for arguments: [String], among programs: [String], canRun: (String) -> Bool) -> String? {
        guard var kept = kept(arguments, among: programs), let first = kept.first else {
            return nil
        }

        // Kept, and not by its own name: by the script's, the argument after it.
        if !programs.contains(lastPart(of: first)), first.hasPrefix("/"), kept[1].contains("/"), canRun(kept[1]) {
            kept.removeFirst()
        }

        return typed(kept)
    }

    /// A program and its arguments as the line that is typed: the program alone, or
    /// `command` in front of them all.
    private static func typed(_ arguments: [String]) -> String {
        guard let program = arguments.first else {
            return ""
        }

        // A first word with `=` in it would be read as a variable to set.
        let first = program.contains("=") ? quoted(program) : word(program)
        let words = [first] + arguments.dropFirst().map(word)

        return (words.count == 1 ? words : ["command"] + words).joined(separator: " ")
    }

    /// An argument as a shell reads it back: as it is when it is made of the
    /// characters no shell reads as anything else, in single quotes otherwise. A `=`
    /// at the start is zsh's word for a program's path, and `%` fish's for a
    /// process.
    static func word(_ argument: String) -> String {
        let isPlain = !argument.isEmpty && !argument.hasPrefix("=") && !argument.hasPrefix("%")
            && argument.unicodeScalars.allSatisfy(plainCharacters.contains)

        return isPlain ? argument : quoted(argument)
    }

    /// The characters that zsh, bash and fish all read as themselves.
    private static let plainCharacters = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._+@%/:,=-".unicodeScalars)

    /// An argument in single quotes, inside which a shell reads every character as
    /// it is; a single quote ends the quoting, is written escaped, and starts it
    /// again.
    ///
    /// Every single quote, by Unicode scalars, which is what a shell goes by: one
    /// with a combining mark after it is another character to Swift, which a search
    /// for the character `'` passes over, and the same quote to a shell.
    private static func quoted(_ argument: String) -> String {
        var quoted = String.UnicodeScalarView()

        for scalar in argument.unicodeScalars {
            if scalar == "'" {
                quoted.append(contentsOf: "'\\''".unicodeScalars)
            } else {
                quoted.append(scalar)
            }
        }

        return "'" + String(quoted) + "'"
    }

    private static func canBeTyped(_ argument: String) -> Bool {
        !argument.unicodeScalars.contains { $0.properties.generalCategory == .control || $0 == "\u{FFFD}" || $0 == "\\" }
    }

    /// What is after the last slash of a path.
    private static func lastPart(of path: String) -> String {
        String(path.split(separator: "/", omittingEmptySubsequences: false).last ?? "")
    }

    /// A program's name in small letters without the version after it: `python` of
    /// `python3.12`, and of `Python`, as a Mac calls the one it runs.
    private static func withoutVersion(_ program: String) -> String {
        var name = Substring(program.lowercased())

        while let last = name.last, last.isNumber || last == "." {
            name.removeLast()
        }

        return String(name)
    }
}
