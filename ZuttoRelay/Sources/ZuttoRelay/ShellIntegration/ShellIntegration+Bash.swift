//
//  ShellIntegration+Bash.swift
//  Zutto
//

nonisolated extension ShellIntegration {
    /// The file bash reads in place of its startup files, as `ENV` names it to a shell
    /// that starts in POSIX mode. It was written from a description of what it has to
    /// do, without another terminal's script, and reworked in Zutto after two reviews.
    ///
    /// - It leaves POSIX mode, puts back what that mode changed (two options, where
    ///   the history is kept, how often mail is looked for) and the person's `ENV`,
    ///   and reads the startup files of a login shell, which every shell Zutto starts
    ///   is, in bash's order, so that the shell is as one started plainly. Each file
    ///   is read on the left of `&&`, so one that leaves `set -e` on and ends with a
    ///   status that is not 0 does not end the shell, as it would not in bash. That
    ///   is kinder than bash where a command fails inside a file: after the file
    ///   switched `-e` on it does not end the shell either, and an `ERR` trap the
    ///   file set does not go off for it.
    /// - From bash 4.4, which has `PS0`, it sets the titles: its entry is first in
    ///   `PROMPT_COMMAND`, which keeps its kind, a text or a list, and hands `$?` on
    ///   from the left of `&&`, where a status that is not 0 sets off neither `set -e`
    ///   nor an `ERR` trap; a piece at the front of `PS0` writes the command's title.
    ///   Both run our functions through `command eval` of a text kept in a list, which cannot
    ///   be exported: in a shell started inside this one that was handed an exported
    ///   `PROMPT_COMMAND` or `PS0`, they run nothing of ours, set nothing and say
    ///   nothing, also under `set -u`, and the entry leaves `$?` as it was.
    /// - The title is the first line of the history's last entry, cut short before
    ///   anything else is done to it, as an entry may be a pasted file: without
    ///   control characters, a tab as a space, 256 characters at most, and only
    ///   well-formed UTF-8, checked byte by byte. A `command ` at its start is left
    ///   out, as Zutto Agent types it in front of a program that comes back with its
    ///   arguments, unless the word after it begins with `-`, an option of `command`.
    /// - Its own part of the file is read with aliases, `set -a` and `nocasematch`
    ///   off, each put back afterwards. It exports nothing, and leaves the functions
    ///   `__zutto_prompt`, `__zutto_title` and `__zutto_last` and the list `__zutto`.
    ///
    /// It sets no title at all when `PROMPT_COMMAND` or `PS0` is read-only, with
    /// `promptvars` off, with the history off, and with a read-only `HISTTIMEFORMAT`
    /// that is not empty.
    ///
    /// Its entry in `PROMPT_COMMAND` also writes, before the empty title and in the
    /// same write, the signal that the shell may be in another folder (`PromptSignal`),
    /// at every prompt, also where no title can be set; only a read-only
    /// `PROMPT_COMMAND`, which takes no entry, leaves the shell without it. The piece
    /// of `PS0` never writes it, nor does a shell that was only handed the entry.
    static let bashScript = #"""
    # Zutto shell integration for bash: names the terminal tab after the command
    # that runs in it, and says at each prompt that the shell may be in another
    # folder.
    #
    # Zutto starts bash with POSIXLY_CORRECT set and ENV naming this file, because
    # that is the only way to load a file without changing the person's own files
    # or bash's arguments (ShellIntegration, in Zutto's sources, says what it sets
    # and when it starts bash plainly). The price is that bash starts in POSIX
    # mode and skips its usual startup files, so part 1 puts that right. Part 2
    # sets the titles.

    # Only an interactive bash gets this far in normal use; anything else that
    # reads the file is left untouched.
    case $- in *i*) ;; *) return ;; esac
    case ${BASH_VERSION-} in '') return ;; esac

    # ---- Part 1: the shell the person would have had (nothing newer than 3.2) --

    # Leave POSIX mode. The variable goes too, so that programs started from here
    # do not inherit it.
    set +o posix
    unset POSIXLY_CORRECT

    # POSIX mode switched these two on and leaving it does not switch them off.
    # inherit_errexit does not exist before bash 4.4.
    builtin shopt -u shift_verbose 2>/dev/null || ((1))
    builtin shopt -u inherit_errexit 2>/dev/null || ((1))

    # bash chose these two defaults while it was in POSIX mode. A value that came
    # in through the environment is marked for export, and is left alone.
    case $(builtin declare -p HISTFILE 2>/dev/null) in
      'declare -'*x*' HISTFILE='*) ;;
      *) HISTFILE=~/.bash_history ;;
    esac
    case $(builtin declare -p MAILCHECK 2>/dev/null) in
      'declare -'*x*' MAILCHECK='*) ;;
      *) MAILCHECK=60 ;;
    esac

    # Give ENV back if the person had one, and keep our variables away from the
    # programs they start.
    if [[ ${ZUTTO_BASH_ENV+set} ]]; then ENV=$ZUTTO_BASH_ENV; else unset ENV; fi
    unset ZUTTO_BASH_ENV

    # Read the startup files of a login shell, in bash's order: Zutto starts login
    # shells only, and a shell that is none gets nothing here. This is done here and
    # not in a function, so that "declare" in those files still makes global
    # variables. A missing file is skipped silently; one that exists but cannot be
    # read gets bash's own error and, as in bash, ends the search.
    #
    # Each file is read on the left of && and ||. The status of the last one is
    # kept for the first prompt, and a file that leaves "set -e" on and ends with a
    # status that is not 0 does not end the shell here, as it would not in bash,
    # for which a startup file is no command. What this costs: a command that fails
    # inside a file after the file itself switched -e on does not end the shell
    # either, where a plain bash would stop there.
    __zutto_status=0
    if builtin shopt -q login_shell; then
      if [[ -e /etc/profile ]]; then
        . /etc/profile && __zutto_status=0 || __zutto_status=$?
      fi
      if [[ -e ~/.bash_profile ]]; then
        . ~/.bash_profile && __zutto_status=0 || __zutto_status=$?
      elif [[ -e ~/.bash_login ]]; then
        . ~/.bash_login && __zutto_status=0 || __zutto_status=$?
      elif [[ -e ~/.profile ]]; then
        . ~/.profile && __zutto_status=0 || __zutto_status=$?
      fi
    fi

    # From here on the person's aliases, functions and options exist. Every command
    # of ours is therefore called through "builtin", which passes functions by, and
    # the rest of this file is read with three options off, which are put back at
    # the end: alias expansion; allexport, which would export every function and
    # variable made below; and nocasematch, under which the letters that say what
    # kind a variable is would be read wrongly. (Each line is read after the one
    # before it has run.)
    case $- in *a*) builtin set +a; __zutto_allexport=1 ;; *) __zutto_allexport= ;; esac
    if builtin shopt -q expand_aliases; then __zutto_aliases=1; else __zutto_aliases=; fi
    if builtin shopt -q nocasematch; then __zutto_nocase=1; else __zutto_nocase=; fi
    builtin shopt -u expand_aliases nocasematch

    # The last command of this file: tidies up and leaves the exit status of the
    # startup files as $? for the first prompt. It is called on the left of &&, so
    # that this status trips neither "set -e" nor an ERR trap.
    __zutto_end() {
      builtin set -- "$1" "$__zutto_allexport"
      if [[ $__zutto_aliases ]]; then builtin shopt -s expand_aliases; fi
      if [[ $__zutto_nocase ]]; then builtin shopt -s nocasematch; fi
      builtin unset -v __zutto_status __zutto_aliases __zutto_nocase __zutto_allexport
      builtin unset -f __zutto_end
      if [[ $2 ]]; then builtin set -a; fi
      builtin return "$1"
    }

    # ---- Part 2: tab titles (bash 4.4 or newer, which has PS0) ------------------

    # Older versions stop here, and never read the rest of the file.
    if ((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 404)); then
      __zutto_end "$__zutto_status" && ((1))
      builtin return
    fi

    # Everything of ours that lasts is in one list, as a list cannot be exported,
    # not even by the person's "set -a". The fixed texts: [1] the empty title, [2]
    # our entry in PROMPT_COMMAND, [3] our piece of PS0, [4] and [5] what those two
    # run. The entry and the piece run them through "eval" of a text taken from
    # this list, so that in a shell that does not have the list, as one started
    # inside this one that was handed an exported PROMPT_COMMAND or PS0, they run
    # nothing of ours and complain of nothing, also under "set -u": there the entry
    # only hands $? on, from a subshell, and the piece adds nothing and sets
    # nothing. That is why each of them reads the list with a default, and why the
    # piece does its sum only where the list is. It is "command eval": that
    # passes a function named eval by, as "builtin eval" would, but only under
    # "command" does bash keep what eval runs on the left of && from tripping
    # "set -e" or an ERR trap.
    #
    # Two numbers in it carry the state:
    #   [6]  1 while our PROMPT_COMMAND entry has run since the last command line,
    #        so a title we set will be taken down again
    #   [7]  1 while a title of ours may still be on the tab
    # The piece of PS0 changes them with arithmetic. That needs no command, so no
    # alias, function or trap can get in the way, and it costs nothing. The result
    # is used as an index: [0] is empty, so the arithmetic adds nothing to PS0.
    __zutto=(
      ''
      $'\e]2;\a'
      'command eval "${__zutto[4]-(exit \$?)}" && ((1))'
      '$(command eval "${__zutto[5]-}" 3>&1 >/dev/null 2>&1)${__zutto[4]+${__zutto[$(( (__zutto[7]=${__zutto[6]-0})*(__zutto[6]=0) ))]-}}'
      '__zutto_prompt "$?"'
      '__zutto_title'
      0
      0
    )

    # Puts the last history entry, as "history" prints it, in __zutto_line. Only
    # called in the subshell of PS0. From bash 5.3 it needs no second process.
    if ((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] >= 503)); then
      builtin eval '__zutto_last() { __zutto_line=${ builtin history 1; }; }'
    else
      __zutto_last() { __zutto_line=$(builtin history 1); }
    fi

    # Runs first in PROMPT_COMMAND and sends the empty title, before the person's
    # own prompt code and PS1, so that a title they set comes later and wins.
    # Before the title, in the same write, goes Zutto's own signal, a sequence
    # with no value: it says that the shell may be in another folder now, and
    # Zutto then asks the system where it is. It goes out at every prompt, also
    # where no title can be set.
    # Our entry calls it as  __zutto_prompt "$?"  on the left of &&, for two
    # reasons: the code after it sees the same $? as without us, and a call there
    # never fires an ERR trap or "set -e", whatever happens inside.
    __zutto_prompt() {
      # PS0 is set here for us, and is not to be exported by the person's "set -a".
      builtin set -- "$1" "$-"
      case $2 in *a*) builtin set +a ;; esac

      builtin printf '\e]98886\a%s' "${__zutto[1]}" >&2
      __zutto[6]=1 __zutto[7]=0

      # Keep our piece in PS0 even when the person's code replaces PS0. printf -v
      # fails quietly on a read-only variable, where "=" would stop the whole
      # command line with an error. The piece stays out with promptvars off, where
      # it would be printed as it is.
      if [[ :$BASHOPTS: == *:promptvars:* ]]; then
        [[ ${PS0-} == *"${__zutto[3]}"* ]] ||
          builtin printf -v PS0 %s "${__zutto[3]}${PS0-}" 2>/dev/null
      else
        __zutto[6]=0
        [[ ${PS0-} == *"${__zutto[3]}"* ]] &&
          builtin printf -v PS0 %s "${PS0//"${__zutto[3]}"/}" 2>/dev/null
      fi

      case $2 in *a*) builtin set -a ;; esac
      builtin return "$1"
    }

    # Runs in a subshell when PS0 is expanded, just before a command line starts.
    # Writes the title sequence to fd 3. Fds 1 and 2 lead nowhere, so that nothing
    # else, not even a trap of the person's, can add to what the terminal gets.
    __zutto_title() {
      builtin trap - DEBUG ERR RETURN
      builtin set +eu
      builtin shopt -u nocasematch

      # Our PROMPT_COMMAND entry is gone, so nothing would take a title down
      # again: set none, and take down the one that may be left.
      if ((!__zutto[6])); then
        ((__zutto[7])) && builtin printf %s "${__zutto[1]}" >&3
        builtin return
      fi

      # The line comes from the history, so a line the history leaves out is never
      # shown: the entry before it is. With the time stamp switched off an entry
      # reads "  12  text"; when HISTTIMEFORMAT is read-only and in use, give up.
      [[ :$SHELLOPTS: == *:history:* ]] || builtin return
      builtin local HISTTIMEFORMAT= || [[ -z $HISTTIMEFORMAT ]] || builtin return
      builtin local text rest
      __zutto_last

      # An entry can be very long, as a pasted here-document is, or one endless
      # line. It is cut short before anything else is done to it, as looking for
      # the end of a line that long takes bash seconds; every step after that
      # works on a short text, whatever was typed.
      text=${__zutto_line:0:4096}
      text=${text%%$'\n'*}
      text=${text#*[0-9][* ] }

      # Without control characters, blanks trimmed, 256 characters. The control
      # characters are listed one by one, because what a range or [:cntrl:] covers
      # depends on the locale. A tab becomes a space, so that the words around it
      # stay apart.
      text=${text//[$'\1\2\3\4\5\6\7\10\13\14\15\16\17\20\21\22\23\24\25\26\27\30\31\32\33\34\35\36\37\177']/}
      text=${text//$'\t'/ }
      text=${text#"${text%%[! ]*}"}
      text=${text%"${text##*[! ]}"}

      # A program that came back with its arguments was typed behind `command`,
      # which is no part of its name. An option of `command` itself stays.
      if [[ $text == "command "[!-[:space:]]* ]]; then
        text=${text#command }
      fi

      text=${text:0:256}

      # The terminal reads the title as UTF-8, whatever the shell's locale is, so
      # the rest is checked byte by byte: no C1 controls (U+0080-U+009F, which can
      # end the sequence) and no byte that is not part of a well-formed character
      # (a lone 0x9C is a C1 control to some terminals). The first three lines
      # drop a character that the cut above left unfinished.
      if builtin local LC_ALL=C; then
        text=${text%[$'\xC2'-$'\xF4']}
        text=${text%[$'\xE0'-$'\xF4'][$'\x80'-$'\xBF']}
        text=${text%[$'\xF0'-$'\xF4'][$'\x80'-$'\xBF'][$'\x80'-$'\xBF']}
        text=${text//$'\xC2'[$'\x80'-$'\x9F']/}
        rest=${text//[$'\xC2'-$'\xDF'][$'\x80'-$'\xBF']/}
        rest=${rest//$'\xE0'[$'\xA0'-$'\xBF'][$'\x80'-$'\xBF']/}
        rest=${rest//[$'\xE1'-$'\xEC'$'\xEE'$'\xEF'][$'\x80'-$'\xBF'][$'\x80'-$'\xBF']/}
        rest=${rest//$'\xED'[$'\x80'-$'\x9F'][$'\x80'-$'\xBF']/}
        rest=${rest//$'\xF0'[$'\x90'-$'\xBF'][$'\x80'-$'\xBF'][$'\x80'-$'\xBF']/}
        rest=${rest//[$'\xF1'-$'\xF3'][$'\x80'-$'\xBF'][$'\x80'-$'\xBF'][$'\x80'-$'\xBF']/}
        rest=${rest//$'\xF4'[$'\x80'-$'\x8F'][$'\x80'-$'\xBF'][$'\x80'-$'\xBF']/}
        # Not well-formed: keep the plain ASCII part only.
        [[ $rest == *[!\ -~]* ]] && text=${text//[!\ -~]/}
      else
        # LC_ALL is read-only, so bytes cannot be looked at: plain ASCII or nothing.
        rest=${text//[ -~]/}
        [[ -z $rest ]] || builtin return
      fi
      [[ $text ]] && builtin printf '\e]2;%s\a' "$text" >&3
    }

    # Hook PROMPT_COMMAND, as the first thing it runs: as the first entry of a
    # list (bash 5.1 runs lists), else in front of the text. A read-only one stays
    # as it is, and then no title is ever set. An exported one is hooked like any
    # other: in a shell it is handed to, our entry runs nothing of ours.
    if [[ ${PROMPT_COMMAND+${PROMPT_COMMAND@a}} == *a* &&
      ${PROMPT_COMMAND@a} != *[Ar]* ]] &&
      ((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] >= 501)); then
      PROMPT_COMMAND=("${__zutto[2]}" "${PROMPT_COMMAND[@]}")
    elif [[ ${PROMPT_COMMAND+${PROMPT_COMMAND@a}} != *A* ]]; then
      builtin printf -v PROMPT_COMMAND %s \
        "${__zutto[2]}${PROMPT_COMMAND:+; $PROMPT_COMMAND}" 2>/dev/null || ((1))
    fi

    __zutto_end "$__zutto_status" && ((1))

    """#
}
