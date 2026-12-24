//
//  ShellIntegration.swift
//  Zutto
//

/// What has a shell name its tab after the command that runs in it: a script for
/// each shell that has one (`IntegratedShell`), which sets the terminal's
/// title (OSC 2) to the command as it starts and to nothing at the prompt, where the
/// tab then shows its folder again. A title the person's own setup sets comes after
/// ours and stays, and so does a program's own.
///
/// At each prompt, before it takes its title down, a script also says that the shell
/// may be in another folder now (`PromptSignal`), so that the tab's folder is asked
/// of the system right then: a tab follows `cd` at once. It says no more than that.
///
/// A shell is handed nothing on its command line. It finds the script through its
/// environment, as it is started: zsh through `ZDOTDIR`, the folder of its startup
/// files, and bash through `ENV`, the file a shell in POSIX mode reads, with
/// `POSIXLY_CORRECT` to start it in that mode. Each script first puts back what was
/// changed to have it read and takes its own variables away, and then reads the
/// person's startup files as the shell would have, so that their setup works as
/// before and a program started in the shell finds none of this in its environment.
///
/// It counts on the shell being started as Zutto starts every shell: as a login
/// shell with a person at it, under its own name, with no arguments.
///
/// The scripts are compiled in (`zshScript`, `bashScript`) and written out by whoever
/// starts the shell (`write(under:)`), so that the program stays one file on Linux.
public nonisolated enum ShellIntegration {
    /// The person's own `ZDOTDIR`, kept for the zsh script to put back.
    static let keptZshFolder = "ZUTTO_ZSH_ZDOTDIR"

    /// The person's own `ENV`, kept for the bash script to put back.
    static let keptBashFile = "ZUTTO_BASH_ENV"

    /// What our own variables begin with: none of them is handed on from the
    /// environment of whoever starts the shell.
    private static let ownPrefixes = ["ZUTTO_ZSH_", "ZUTTO_BASH_"]

    /// What bash expands in `ENV` before it reads the file it names, as in a text in
    /// double quotes: each is written with a backslash before it.
    private static let expandedByBash: Set<Unicode.Scalar> = ["\\", "$", "`"]

    /// The options POSIX mode switches on and the bash script switches off again: a
    /// person who asked for one of them in `BASHOPTS` would lose it.
    private static let optionsOfPOSIXMode: Set<Substring> = ["inherit_errexit", "shift_verbose"]

    /// How an exported function is named in the environment, before and after its
    /// name: bash's own way, and the one some systems' bash had for a while in 2014.
    private static let exportedFunction = (prefix: "BASH_FUNC_", suffixes: ["%%", "()"])

    /// The builtins POSIX calls special, which no function may be named after in
    /// POSIX mode: bash refuses an exported one with an error while it starts.
    private static let specialBuiltins: Set<Substring> = [
        "break", ":", ".", "continue", "eval", "exec", "exit", "export", "readonly", "return", "set", "shift", "times", "trap", "unset",
    ]

    /// Where a system's own zsh startup file is, which zsh reads before ours: the
    /// path zsh is built with, and the one Linux distributions build theirs with.
    static let systemZshFiles = ["/etc/zshenv", "/etc/zsh/zshenv"]

    /// Changes the variables a program is started with so that it reads its script, when
    /// it is a shell that has one: what whoever starts a shell outside this library
    /// calls, with the folder `scripts(forShellAt:under:)` handed it.
    public static func add(_ scripts: String, forShellAt executable: String, to variables: inout [String: String]) {
        guard let shell = IntegratedShell(executable: executable) else {
            return
        }

        add(scripts, for: shell, to: &variables)
    }

    /// Changes the variables a shell is started with so that it reads its script.
    ///
    /// bash is left as it is where a start in POSIX mode would show (`startsPlainly`).
    ///
    /// - Parameter scripts: The folder the scripts were written to (`write(under:)`).
    static func add(_ scripts: String, for shell: IntegratedShell, to variables: inout [String: String]) {
        for name in variables.keys where ownPrefixes.contains(where: name.hasPrefix) {
            variables[name] = nil
        }

        switch shell {
        case .zsh:
            variables[keptZshFolder] = variables["ZDOTDIR"]
            variables["ZDOTDIR"] = folder(of: .zsh, in: scripts)

        case .bash:
            guard !startsPlainly(with: variables) else {
                return
            }

            variables[keptBashFile] = variables["ENV"]
            variables["ENV"] = escapedForBash(file(of: .bash, in: scripts))
            variables["POSIXLY_CORRECT"] = "1"
        }
    }

    /// Whether bash is started without its script, because the script could not make
    /// the shell what a plain start makes it:
    ///
    /// - The person asked for POSIX mode themselves (`POSIXLY_CORRECT`, or
    ///   `POSIX_PEDANTIC`, which bash reads alike).
    /// - Their environment has `SHELLOPTS`: a bash that starts in POSIX mode drops
    ///   the options it lists, and the script cannot see what they were.
    /// - Their `BASHOPTS` lists an option POSIX mode switches on, which the script
    ///   switches off again.
    /// - They export a function that POSIX mode refuses, with an error while bash
    ///   starts: one whose name is no plain name, or a special builtin's.
    static func startsPlainly(with variables: [String: String]) -> Bool {
        if variables["POSIXLY_CORRECT"] != nil || variables["POSIX_PEDANTIC"] != nil || variables["SHELLOPTS"] != nil {
            return true
        }

        if let options = variables["BASHOPTS"], !optionsOfPOSIXMode.isDisjoint(with: options.split(separator: ":")) {
            return true
        }

        return variables.keys.contains { name in
            guard name.hasPrefix(exportedFunction.prefix), let suffix = exportedFunction.suffixes.first(where: name.hasSuffix) else {
                return false
            }

            let function = name.dropFirst(exportedFunction.prefix.count).dropLast(suffix.count)

            return !isPlainName(function) || specialBuiltins.contains(function)
        }
    }

    /// Whether a function's name is letters of ASCII, digits and `_`, with no digit
    /// first: what POSIX mode takes.
    private static func isPlainName(_ name: Substring) -> Bool {
        let isDigit: (Unicode.Scalar) -> Bool = { ("0"..."9").contains($0) }

        guard let first = name.unicodeScalars.first, !isDigit(first) else {
            return false
        }

        return name.unicodeScalars.allSatisfy { scalar in
            scalar == "_" || isDigit(scalar) || ("a"..."z").contains(scalar) || ("A"..."Z").contains(scalar)
        }
    }

    /// A path as `ENV` names it: bash expands the value before it reads the file. By
    /// Unicode scalars, as bash reads it: with a combining mark after it, one of them
    /// is another character to Swift.
    static func escapedForBash(_ path: String) -> String {
        var escaped = String.UnicodeScalarView()

        for scalar in path.unicodeScalars {
            if expandedByBash.contains(scalar) {
                escaped.append("\\")
            }

            escaped.append(scalar)
        }

        return String(escaped)
    }
}
