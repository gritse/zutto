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

`hangar-session connect <name>` says how it went by its status: 69 when no session of that name listens, 75 when one is there and does not answer, 77 when what listens there is another user's.

## Updating

Copy the new file beside the old one and move it over: `mv hangar-session.new hangar-session`. Do not write into the file that is there. Sessions that run keep the program they were started with, and end with their shells.

## Where sessions are

Each session listens on a socket in `/tmp/hangar-<your user id>/`, a folder for you alone. `ls` there shows the sessions that run, by name. The folder is the same from every login, which is how a later connection finds a session again.

A session keeps the system's cleaner of `/tmp` away from that folder for as long as it runs. If the socket's file is deleted all the same, a session without a window makes it again within half a minute. One that a window is connected to goes on working and makes it again when that window goes, or at once at `kill -USR1 <pid>`.

`kill <pid>` ends a session, with its shell and what runs in it.

## The log

```
journalctl -t hangar-session
```

Each line has the session's process id. Lines carry reasons and numbers, never what was typed or printed.

## Logging out, restarts

- **Logging out** does not end a session on a machine as Debian and Ubuntu set it up: with every connection closed, the session and its shell run on, and the next connection finds them. Lingering (`loginctl enable-linger`) is not needed for that. Seen on Ubuntu 26.04 with systemd 259.
- **Where an administrator set `KillUserProcesses=yes`** in `logind.conf`, logging out ends everything you left running, sessions included, as it ends tmux there.
- **A restart** of the machine ends every session, and empties `/tmp`.
