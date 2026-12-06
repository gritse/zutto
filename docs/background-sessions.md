# Sessions that run in the background

With `experimental-relay = true` in the config, each tab on this Mac runs in a session:
a process that holds the tab's shell and goes on when Hangar quits. The next launch finds
it again, with what runs in it, its screen and its scrollback. Tabs without the setting
are as they always were, and nothing here applies to them.

Since 0.4.1 the sessions are started by a small background part of Hangar, its
**daemon**, which macOS keeps running. This page says what that means for you.

## What you will see

- **One notification, the first time a session is started:** "App Background Activity:
  “Hangar” can run in the background." Nothing is asked: no password, no approval.
- **A row for Hangar** under System Settings ▸ General ▸ Login Items & Extensions ▸
  Background App Activity, with a switch, on.
- **One question about the local network**, the first time a session is started: "Allow
  “Hangar” to find devices on local networks?" See "Permissions" below.
- **Nothing in the Dock** while Hangar is quit and sessions run: no tile, no dot.

The daemon starts when you log in and does nothing until Hangar asks it for a session. It
is Hangar's own program, started as `Hangar daemon`, and so is each session,
`Hangar session serve …`: Activity Monitor and `ps` show several processes named Hangar.

## What a session lives through

| What happens | The sessions |
|---|---|
| You quit Hangar, or it crashes | run on, and the next launch finds them |
| You force quit Hangar (⌘⌥Esc) | run on |
| Hangar is updated | run on, with the program they were started from and with Hangar's permissions; new tabs get the new one |
| You turn Hangar off under Background App Activity | the ones that run stay; see below for new ones |
| You restart the Mac | end. The tabs come back with new shells, and Claude Code is resumed |
| You close a tab | that tab's session ends, as before |

Sessions that were started before 0.4.1 are found again as they are. They still end with
a Force Quit, as they did, until their tabs are closed.

## Permissions

A program in a session asks macOS for what Hangar is asked about: the question names
Hangar, and your answer holds for every tab. That covers the local network, the
microphone, the camera, your Desktop, Documents and Downloads folders, other apps
(automation), contacts, calendars, reminders and photos.

Before 0.4.1 this stopped working when Hangar quit: a program in a session that was still
running could no longer reach the local network, and `ssh` to a machine at home failed
with "No route to host" until the tab was closed and a new one opened. Now a session
keeps Hangar's permissions for as long as it runs.

**The local network.** macOS does not ask when a program merely connects. An app you were
never asked about is refused without a word. So Hangar makes the system ask once, the
first time a session is started, on this Mac or on a machine you listed. If you choose
"Don't Allow", programs in your tabs cannot reach other devices on your network, and
neither can Hangar's `ssh` to a machine there: turn Hangar on under System Settings ▸
Privacy & Security ▸ Local Network.

## Turning background activity off

The switch under Login Items & Extensions is yours. With it off:

- macOS stops the daemon. The sessions that run stay.
- Hangar starts new sessions itself. They work, but they belong to the app again: they
  end when Hangar quits, and with a Force Quit.
- A warning sign appears at the bottom of Hangar's sidebar, and says so. Its button opens
  the settings.

Turn the switch on again, and the next tab is started by the daemon. The same warning
appears when the daemon cannot be used for another reason, which its text names.

## From a terminal

```sh
/Applications/Hangar.app/Contents/MacOS/Hangar agent status       # not registered, enabled, or requires approval
/Applications/Hangar.app/Contents/MacOS/Hangar agent unregister   # removes the daemon; sessions that run stay
```

Hangar registers the daemon again the next time a session is started. Nothing in the app
removes it.

**Do not use `killall Hangar` or `pkill -x Hangar`** to quit a stuck Hangar: the daemon
and every session have that name, and all of them would end. Quit the app with ⌘Q or
Force Quit, which leave the sessions alone, or kill the one process whose command line is
the app alone, with nothing after the program but options that start with a dash:

```sh
pkill -f 'Hangar\.app/Contents/MacOS/Hangar( -|$)'
```

To see what runs:

```sh
ps -axo pid,ppid,command | grep '[H]angar'
```

`Hangar daemon` is the daemon, `…/Hangar session serve <socket>` a session, with the
daemon as its parent, and the line that ends in `/Hangar`, or goes on with an option
that starts with a dash, the app. To end one session,
close its tab, or `kill` that one process.

## Moving the app

Move Hangar to another folder while it is quit, and the next launch finds a daemon that
still starts sessions from where the app was. Hangar notices by the daemon's path, has
it start again, and registers the agent anew from where the app is now: the first new
tab may take a few seconds. Tabs that were running keep running.

## Developers

- A debug build (`com.secfolder.Hangar.debug`) has its own daemon, its own row and its own
  permissions, and keeps its sockets in `$TMPDIR/hangar-debug/`.
- A rebuilt app finds the daemon of the build before it, tells by the program's file that
  it is another build, and has it start again. Xcode's debugger is attached to the app,
  not to the daemon: attach to the daemon by its pid, or run
  `Hangar daemon --socket <absolute path>` by hand.
- `docs/server-research.md`, section 12.10, has how it is built and what was measured.
