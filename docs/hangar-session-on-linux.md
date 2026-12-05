# hangar-session on a Linux machine

`hangar-session` is the program that holds the shell of a tab in a session, so that what runs in it keeps running when the connection drops or Hangar quits. For tabs on a Linux machine, the program has to be on that machine. Hangar installs nothing there: you copy one file, once per version. How Hangar is told which machines there are is in `remote-machines.md`.

## Which file

One static program for each CPU, with nothing to install beside it. `uname -m` on the machine says which:

| `uname -m` | File |
|---|---|
| `x86_64` | `x86_64/hangar-session` |
| `aarch64` | `aarch64/hangar-session`. Built, and not run on a real machine yet |

They are built on a Mac with `HangarSessionPackage/build.sh all`, and land in `HangarSessionPackage/.build/linux/`. Each is about 59 MB, and 23 MB as the `.gz` beside it.

## Where to put it

Into a folder on the `PATH` that a command run through ssh sees. That is not always the `PATH` of your terminal: a command through ssh starts a shell that is neither a login shell nor interactive, and reads fewer files.

- **With root:** `/usr/local/bin`.
- **Without:** `~/.local/bin`, and a line that puts it on the `PATH` where such a shell reads it:
  - **bash** on Debian and Ubuntu: `export PATH="$HOME/.local/bin:$PATH"` as the very first line of `~/.bashrc`, above the lines under "If not running interactively", which end the file for a command through ssh.
  - **zsh:** the same line in `~/.zshenv`.

To check, from the Mac:

```
ssh host 'echo $PATH'
ssh host hangar-session
```

The second has to print the program's usage and end with status 64. "command not found" and status 127 mean that the folder is not on that `PATH`.

## What the program exits with

Hangar goes by the status alone, and so can a script. The numbers keep their meaning from one version to the next.

| Status | `start <name>` | `connect <name>` | `end <name>` |
|---|---|---|---|
| 0 | The session listens. Its process id is the first line printed | The connection ended | The session was told to end. Its process id is the first line printed |
| 64 | Not a command of this version, or no session is named | the same | the same |
| 69 | The session could not listen | No session of that name listens | No session of that name listens |
| 70 | The session ended before it said anything | | |
| 71 | A pipe or the session's process could not be made | Something is there that cannot be connected to | The session could not be told |
| 73 | A session of that name listens already, and is left as it is | | |
| 75 | The session did not listen in time | A session is there and does not answer | A session is there and does not answer |
| 77 | | What listens there is another user's | What listens there is another user's |

Of these, only 69 from `connect` means by itself that a session is gone. 0 from `connect` means that the connection ended, which is the end of the session only when the session had spoken on it: `connect` ends with 0 too when its own input ends. Hangar gives a tab a new session in those two cases alone, 69 and a session that spoke and then ended. 64 from a command the program does not know means that the program is older than the Hangar that asks.

Through ssh three more can come back, none of them the program's: 127 when the machine's shell did not find the program, 126 when it found a file it may not run, and 255 when ssh itself did not reach the machine.

## The shell a session starts

A tab on the machine does not say which shell to start: the session chooses, on the machine.

- **The shell** is the one `SHELL` names in the environment `ssh` gives a command, when that is a program that can be run. Otherwise the shell of your account in `/etc/passwd`, and otherwise `/bin/sh`. An account that only a directory service knows (LDAP, SSSD) is found through `SHELL`.
- **It is a login shell,** so it reads your profile: its `PATH` is your terminal's, not the short one of a command through ssh.
- **It starts in your home folder.**
- **Its environment** is the one `ssh` gave `hangar-session start`, without what was about that connection (`SSH_CONNECTION`, `SSH_CLIENT`, `SSH_TTY`, `SSH_AUTH_SOCK`), which is gone by the time a later connection finds the session. `TERM`, `COLORTERM`, `TERM_PROGRAM` and `TERM_PROGRAM_VERSION` are Hangar's.
- **What can go stale:** `XDG_RUNTIME_DIR` and `DBUS_SESSION_BUS_ADDRESS` are the ones of the login that started the session, as in tmux.

A session of an older `hangar-session` cannot choose its shell. Hangar then says that the program on the machine is older than it needs.

## Updating

Copy the new file beside the old one and move it over: `mv hangar-session.new hangar-session`. Do not write into the file that is there. Sessions that run keep the program they were started with, and end with their shells.

## Where sessions are

Each session listens on a socket in `/tmp/hangar-<your user id>/`, a folder for you alone. `ls` there shows the sessions that run, by name. The folder is the same from every login, which is how a later connection finds a session again.

A session keeps the system's cleaner of `/tmp` away from that folder for as long as it runs. If the socket's file is deleted all the same, a session without a window makes it again within half a minute. One that a window is connected to goes on working and makes it again when that window goes, or at once at `kill -USR1 <pid>`.

`hangar-session end <name>` ends a session, with its shell and what runs in it, and prints the process id of the session it told. `kill <pid>` does the same.

## The log

```
journalctl -t hangar-session
```

Each line has the session's process id. Lines carry reasons and numbers, never what was typed or printed.

## Logging out, restarts

- **Logging out** does not end a session on a machine as Debian and Ubuntu set it up: with every connection closed, the session and its shell run on, and the next connection finds them. Lingering (`loginctl enable-linger`) is not needed for that. Seen on Ubuntu 26.04 with systemd 259.
- **Where an administrator set `KillUserProcesses=yes`** in `logind.conf`, logging out ends everything you left running, sessions included, as it ends tmux there.
- **A restart** of the machine ends every session, and empties `/tmp`.
