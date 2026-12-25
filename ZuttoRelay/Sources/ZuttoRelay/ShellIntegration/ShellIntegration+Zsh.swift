//
//  ShellIntegration+Zsh.swift
//  Zutto
//

nonisolated extension ShellIntegration {
    /// The file zsh reads in place of the person's own `.zshenv`, as `ZDOTDIR` names
    /// its folder. It was written for Zutto, from the list of what it has to do and
    /// from zsh's manual, with no other terminal's script at hand.
    ///
    /// - It puts the person's `ZDOTDIR` back, or takes ours away, and reads their
    ///   `.zshenv` at the top level, so that every later startup file is theirs. For
    ///   a person with none of zsh's startup files, zsh's own offer to set them up,
    ///   which it made in our folder, is made again in theirs.
    /// - In a shell with a person at it, it defines its functions in one command,
    ///   under zsh's own options and without aliases, and puts them first in their
    ///   lists at the first prompt, when every startup file has been read.
    /// - At each prompt it writes the signal that the shell may be in another folder
    ///   (`PromptSignal`) and, after it and in the same write, the empty title.
    /// - It exports nothing, and leaves no variable behind.
    ///
    /// What is outside that one command is read under whatever options and aliases
    /// the startup files before it left, and is written to read the same under all
    /// of them.
    static let zshScript = #"""
    # Zutto's shell integration for zsh: names the tab after the command that runs, and
    # says at each prompt that the shell may be in another folder.
    #
    # zsh reads this file where it expects the person's own `.zshenv`: it was started
    # with `ZDOTDIR` naming this file's folder. `/etc/zshenv` was read before it and may
    # have set any option and made any alias, so out here no brace shares a line with
    # what it holds, and every command's name stands behind a backslash.

    # The person's own folder for their startup files again, or none, as it was.
    case "${ZUTTO_ZSH_ZDOTDIR+kept}" in
        kept) ZDOTDIR="${ZUTTO_ZSH_ZDOTDIR}" ;;
        *) \builtin \unset "ZDOTDIR" ;;
    esac

    \builtin \unset "ZUTTO_ZSH_ZDOTDIR"

    # zsh offers a person who has none of its startup files to set them up. It looked
    # for them before it read this file, in this file's folder, where it found this one:
    # it is asked to look again, in their folder, and what it asks is theirs to see.
    if [[ -o interactive && ! -e "${ZDOTDIR-$HOME}/.zshenv" && ! -e "${ZDOTDIR-$HOME}/.zprofile" && ! -e "${ZDOTDIR-$HOME}/.zshrc" && ! -e "${ZDOTDIR-$HOME}/.zlogin" ]]; then
        \builtin \zmodload "zsh/newuser" || \builtin \true
        \builtin \zmodload "-u" "zsh/newuser" 2> /dev/null || \builtin \true
    fi

    # Their own `.zshenv`, read at the top level, as zsh would have read it. The startup
    # files after it zsh reads itself, from their folder.
    if [[ -r "${ZDOTDIR-$HOME}/.zshenv" ]]; then
        \builtin \source "${ZDOTDIR-$HOME}/.zshenv" || \builtin \true
    fi

    [[ -o interactive ]] || \builtin \return "0"

    # What follows is one command, so that nothing can stop halfway through it. The
    # functions in it are read with zsh's own options and without aliases, whatever the
    # person's are, and run that way too: zsh puts the person's options back as each of
    # them returns.
    #
    # `_zutto_precmd`, at the prompt: Zutto's own signal, a sequence with no value that
    # says the shell may be in another folder now, upon which Zutto asks the system where
    # it is; and after it, in the same write, no title, which leaves the tab its folder's
    # name. The signal is first, so that the folder is asked for before the title goes.
    #
    # `_zutto_title`, as a command starts: its first line as the title, a tab in it as a
    # space, without the blanks around it, 256 characters at most, and only what is a
    # character that prints: no control characters, and no byte that is part of no
    # character, as the terminal reads a byte 0x9C on its own as the end of the title and
    # shows what follows it as text. The terminal reads the title as UTF-8, whatever the
    # shell's own locale is, so the line is read as UTF-8 for this, in a locale the
    # function sets for itself; on a system that has neither of the two it tries, where
    # the letter below is not one character, only the plain ASCII of the line is kept.
    # A `command ` at its start is left out, as Zutto Agent types it in front of a
    # program that comes back with its arguments and it is no part of the program's
    # name, unless the word after it begins with `-`, an option of `command` itself.
    # Its first argument says whether a line with a space before it is kept out of the
    # history, and so may be a secret and is no title; the others are what zsh hands a
    # function before a command. It sets no title that the prompt would not take back:
    # none once `_zutto_precmd` is off its list.
    #
    # `_zutto_first_prompt`, at the first prompt, when every startup file was read: it
    # puts the other two first of what runs before a prompt and before a command, so that
    # a title the person's own setup sets there comes after ours and stays. Lists that
    # may not be changed are left as they are, and nothing of this stays.
    \builtin \emulate "zsh" "-o" "no_aliases" "-c" '
        _zutto_precmd() {
            builtin print -n "\e]98886\a\e]2;\a" > /dev/tty
        } 2> /dev/null

        _zutto_title() {
            builtin local kept=$1 line=$2
            builtin local -a lines

            if [[ -z $line ]]; then
                line=$3
            elif [[ $kept == hidden && $line == " "* ]]; then
                builtin return 0
            fi

            if (( ! ${precmd_functions[(Ie)_zutto_precmd]:-0} )); then
                builtin return 0
            fi

            builtin local LC_ALL=C.UTF-8 letter="é"

            if (( ${#letter} != 1 )); then
                LC_ALL=en_US.UTF-8
            fi

            lines=("${(@f)line}")
            line=${lines[1]//[[:blank:]]/ }

            if (( ${#letter} == 1 )); then
                line=${line//[^[:print:]]/}
            else
                line=${line//[^ -~]/}
            fi

            line=${line#"${line%%[^[:space:]]*}"}
            line=${line%"${line##*[^[:space:]]}"}

            if [[ $line == "command "[^-[:space:]]* ]]; then
                line=${line#command }
            fi

            if [[ -n $line ]]; then
                builtin printf "\e]2;%s\a" "${line[1,256]}" > /dev/tty
            fi

            builtin return 0
        } 2> /dev/null

        _zutto_first_prompt() {
            builtin unfunction _zutto_first_prompt

            if [[ ${(t)precmd_functions} == *readonly* || ${(t)preexec_functions} == *readonly* ]]; then
                builtin unfunction _zutto_precmd _zutto_preexec _zutto_title
                builtin return 0
            fi

            precmd_functions=(_zutto_precmd ${${precmd_functions:#_zutto_first_prompt}:#_zutto_precmd})
            preexec_functions=(_zutto_preexec ${preexec_functions:#_zutto_preexec})

            _zutto_precmd
        }

        if [[ ${(t)precmd_functions} != *readonly* ]]; then
            precmd_functions+=(_zutto_first_prompt)
        fi
    '

    # What zsh runs before a command is defined out here, where it sees the person's own
    # options as a command starts: whether the history leaves out a line with a space
    # before it.
    _zutto_preexec() {
        if [[ -o hist_ignore_space ]]; then
            \_zutto_title "hidden" "$@"
        else
            \_zutto_title "shown" "$@"
        fi
    }

    """#
}
