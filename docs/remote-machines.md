# Remote machines

Hangar knows the machines you list in one file, and no others: nothing is taken from `~/.ssh/config`.

Nothing uses the machines yet: until workspaces can run on a remote machine (#16), the list is read and written to the log, and that is all.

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

A machine is known by its name, and that is what a workspace on it will remember. So changing a machine's `destination` keeps it the same machine, and changing its `name` makes it another one.

The file is JSON, so it takes no comments.

## What is refused

A machine that cannot be taken is left out, and the others are still read:

- **A destination that starts with `-`.** `ssh` would read it as an option, and an option such as `-oProxyCommand=…` runs a program on your Mac.
- **A destination that is empty, or has a space, a line break or another control character in it.** No destination has one, and the port and the user go into `~/.ssh/config` or into the forms `user@host` and `ssh://user@host:2222`.
- **A name that shows nothing,** as one made of spaces is, **or that has a line break or another control character in it.**
- **A second machine with a name that is taken.** The first one is kept.
- **An entry without a `name` or a `destination`,** or with a value of the wrong kind: both are text, and `enabled` is `true` or `false`.

Spaces around a name or a destination are dropped. Everything else about a destination is left to `ssh`: Hangar does not look the host up.

A field Hangar does not know is ignored, and the machine it is in is still read. It is named in the log, so a slip such as `"enable": false` shows there. Of a field written twice in one machine the first is read, and nothing is said.

A file that is not JSON, or whose `machines` is not a list, gives no machines at all.

## When it is read

At launch, and with ⇧⌘, (Reload Configuration in the Hangar menu), together with the config. The file is not watched: a change waits for one of the two.

When the file cannot be read at a reload, the machines read before stay. At launch there are none. A link that leads to no file is a file that cannot be read, not a missing one.

## Where problems are reported

In the log only: Console, or

```
log show --last 5m --predicate 'subsystem == "com.secfolder.Hangar" AND category == "Remotes"'
```

- One line for each machine that was read: `Remote machine "Build box": ci@build.example.com, switched off`.
- One line for each thing that was left out: `Ignored in remotes.json: a second machine named "Playground"`. A machine without a name is told by its place in the list, counted from 1. The name of a field Hangar does not know is cut after 40 characters, and a control character in it is written as its number, such as `\u{A}`.
- One line when the file could not be read. For a file that is not JSON it has the line and the column where the reading stopped, and for one that could not be opened the system's reason, such as "Permission denied".
- No line when there is no file.

The destinations in those lines are readable by anyone who can read the log of your Mac.
