# Remote machines

Hangar knows the machines you list in one file, and no others: nothing is taken from `~/.ssh/config`. A workspace can be made on a machine in the list, and every tab in it is then a session on that machine: what runs in it keeps running when the connection drops, the Mac sleeps or Hangar quits.

Before the first workspace on a machine, copy `hangar-session` there: `hangar-session-on-linux.md` says how. Hangar installs nothing.

## The file

`~/.config/hangar/remotes.json`, beside `config`. With `HANGAR_HOME` set, it is `remotes.json` in that folder. The file may be a link. Hangar only reads it.

```json
{
  "machines": [
    { "name": "Playground", "destination": "playground" },
    { "name": "Build box", "destination": "ci@build.example.com", "enabled": false }
  ]
}
```

The machines are shown in the order they are listed. With no file, or an empty one, there are no machines.

| Field | What it is |
|---|---|
| `name` | What the machine is called in Hangar. Each machine needs a name of its own; `Playground` and `playground` are two names. |
| `destination` | Where `ssh` connects: a host from your `~/.ssh/config`, `user@host`, or anything else you would write after `ssh`. |
| `enabled` | `false` switches the machine off without taking it out of the list. Left out, the machine is in use. |

Hangar keeps no keys, ports, jump hosts or options. They belong in `~/.ssh/config`, under the host the destination names.

A machine is known by its name, and that is what a workspace on it remembers. So changing a machine's `destination` keeps it the same machine, and changing its `name` makes it another one.

The file is JSON, so it takes no comments.

## What is refused

A machine that cannot be taken is left out, and the others are still read:

- **A destination that starts with `-`.** `ssh` would read it as an option, and an option such as `-oProxyCommand=…` runs a program on your Mac.
- **A destination that is empty, or has a space, a line break or another control character in it.** No destination has one, and the port and the user go into `~/.ssh/config` or into the forms `user@host` and `ssh://user@host:2222`.
- **A name that shows nothing,** as one made of spaces is, **or that has a line break or another control character in it.**
- **A second machine with a name that is taken.** The first one is kept. Characters that show nothing at the start or the end of a name, such as a word joiner, are dropped before names are compared, so two names that look the same are one name.
- **An entry without a `name` or a `destination`,** or with a value of the wrong kind: both are text, and `enabled` is `true` or `false`.

Spaces around a name or a destination are dropped. Everything else about a destination is left to `ssh`: Hangar does not look the host up.

A field Hangar does not know is ignored, and the machine it is in is still read. It is named in the log, so a slip such as `"enable": false` shows there. Of a field written twice in one machine the first is read, and nothing is said.

A file that is not JSON, or whose `machines` is not a list, gives no machines at all.

## When it is read

At launch, and with ⇧⌘, (Reload Configuration in the Hangar menu), together with the config. The file is not watched: a change waits for one of the two.

When the file cannot be read at a reload, the machines read before stay. At launch there are none. A link that leads to no file is a file that cannot be read, not a missing one, and so is a config folder that is such a link.

## Workspaces on a machine

Once the file lists a machine that is in use, the sidebar groups the workspaces by machine: "This Mac" first, then each machine in the order of the file, each under a header with its name. Without such a machine the sidebar looks as it always did.

- **A new workspace on a machine:** click the "+" that shows on the machine's header under the pointer, or right-click the header and choose New Workspace, or File ▸ New Workspace On, or, with `window-show-toolbar = true`, use the arrow beside the "+" in the toolbar (a long press works too). A click on a "+", and ⌘N's New Workspace, make one on this Mac as before. The "+" at the bottom of the sidebar has no arrow.
- **A machine with no workspace** still has its header.
- **Every tab** of such a workspace is a session on the machine, started with the shell your account has there, as a login shell, in your home folder there. New tabs start in the home folder too (#18).
- **A workspace stays on its machine.** It can be dragged to another place among the workspaces of its machine, and a tab can be dragged onto another workspace of the same machine. Neither moves to another machine.
- **Quitting Hangar** leaves the sessions running, and never asks about them. The next launch says "Connecting to <machine>…" and then shows each tab as it is by then. A tab whose session is gone, because the machine restarted or its shell ended, gets a new session there. Only the machine can say that a session is gone: it answered, and no such session listens there, or the session said that it ended. A machine that was not reached, a program that is missing there and a connection that broke say nothing of the kind, and the tab then waits for Reconnect.
- **Closing a tab** ends its session on the machine. Hangar asks first when a program has the terminal there, as "a program on the remote machine": it does not know the program's name, and does not see a job in the background (#19).
- **Claude Code** in such a tab shows its dot and its logo. Its session is not tracked, saved or resumed there yet (#20).
- **A tab with no name and no title** is called after its machine.

## One connection per machine

Hangar runs the system's `ssh`, so everything in your `~/.ssh/config` applies: keys, the agent, jump hosts. All tabs of a machine share one connection, which `ssh` keeps for ten minutes after its last use (`ControlPersist`): a launch soon after a quit asks nothing again. Its socket is in `hangar-ssh/` inside your temporary folder (`getconf DARWIN_USER_TEMP_DIR`).

**A machine on your own network** is reached with Hangar's permission for the local network, which macOS asks about once, the first time a session is started: "Allow “Hangar” to find devices on local networks?". Without it, `ssh` to such a machine fails with "No route to host", though the same line works in Terminal. Turn Hangar on under System Settings ▸ Privacy & Security ▸ Local Network (`docs/background-sessions.md`).

Hangar's own connections never ask you anything. When `ssh` needs a password, a passphrase or an answer about the machine's key, the tab says that the machine was not reached, with what `ssh` said. Then:

1. Right-click the machine's header and choose **Log In…**. A tab on this Mac opens with the `ssh` line that logs in, and `ssh` asks you there.
2. Choose **Reconnect** on the header, or **Reconnect Tab** in the Window menu (`reconnect_tab` for a key of your own).

Nothing is retried by itself (#17). A tab that lost its connection says so, says that its session keeps running, and waits for Reconnect.

After the Mac slept or changed networks, the shared connection can be one that `ssh` still keeps and that no longer reaches the machine. Tabs that are open look frozen until `ssh` notices, and a new tab says after about twenty seconds that the machine was not reached. Reconnect Tab then has the connection tried through and through, ends it when it does not answer within half a minute, and the next Reconnect makes a new one.

A machine's `sshd` takes ten sessions on one connection unless its `MaxSessions` says otherwise. Past ten tabs on a machine, `ssh` makes a connection of its own for each further tab, which works with keys or an agent and fails where a password is needed: that tab says the machine was not reached, and the ten that ride the shared connection go on working. Raise `MaxSessions` there, or use a key.

Hangar never ends a connection because a try failed. It ends one when the machine is switched off, removed or reached elsewhere, and `ssh` itself ends one that nothing used for ten minutes. A tab that is opened after that makes the connection again by itself where a key or an agent does it, and says that the machine was not reached where a password is needed: Log In… again.

## What reading the file again does to open workspaces

- **Nothing changed for a machine:** its tabs are not touched.
- **`"enabled": false`:** the machine's header and its workspaces go out of sight, and Hangar lets go of its connection at once. The sessions run on. `true` and ⇧⌘, bring the workspaces back, connected to the same sessions.
- **Removed or renamed, or its entry is refused now:** the workspaces stay, under the name they were saved with and a warning, and say "<name> is not in remotes.json". Nothing is connected. Put the machine back under that name and press ⇧⌘, to connect them again. Closing such a workspace leaves its sessions on the machine.
- **Another `destination`:** the tabs let go, the old connection is ended, and the tabs look for their sessions where the machine is reached now.
- **A file that cannot be read:** everything stays as it was.

## Sessions that are left behind

A session stays on the machine when Hangar could not tell it to end: its tab was closed while the machine was not reached, or its workspace was closed while the machine was not in the list. Nothing lists them in Hangar yet (#19). On the machine:

```
ls /tmp/hangar-$(id -u)/
hangar-session end <name>
```

A session of a debug build is named `hangar-debug-<id>`, and one of a release build `hangar-<id>`.

## Where problems are reported

In the sidebar: while the file could not be read, or something in it was left out, a warning sign is at the bottom. A click shows the lines. And in the log: Console, or

```
log show --last 5m --predicate 'subsystem == "com.secfolder.Hangar" AND category == "Remotes"'
```

- One line for each machine that was read: `Remote machine "Build box": ci@build.example.com, switched off`.
- One line for each thing that was left out: `Ignored in remotes.json: a second machine named "Playground"`. A machine without a name is told by its place in the list, counted from 1. The name of a field Hangar does not know is cut after 40 characters, and a control character in it is written as its number, such as `\u{A}`.
- One line when the file could not be read. For a file that is not JSON it has the line and the column where the reading stopped, and for one that could not be opened the system's reason, such as "Permission denied".
- No line when there is no file.

The destinations in those lines are readable by anyone who can read the log of your Mac.

What happens to a machine's sessions and connections is in the category `Remote`: which session was started, found again or could not be, and how the `ssh` that carried a connection ended.
