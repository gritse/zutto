# Project structure

## One view per file

Every view gets its own file, named after the type. This covers SwiftUI views, shapes, `NSViewRepresentable` wrappers and `NSView` subclasses. Do not put a second view in an existing view's file, even a small private helper.

Model types follow the same rule: one type per file.

## Feature folders

Files that belong to one logical group live in a folder named after it, under `Zutto/`. A feature's model and store types go in the same folder as its views.

```
Zutto/
├── App/            the app itself: the entry point, the app delegate, the services it hands the
│                   window's store, and where the app keeps its files
├── Window/         the window's root view, the guard that asks before the window closes,
│                   the window's sizes (the one it first opens at, the smallest), and
│                   `WindowSizer` with its view and request, which give it the size the
│                   config asks for
├── Workspaces/     the window's state: model, state, action, effect, reducer, store, the parts
│                   of the state the views read and bind to, what was selected before (the
│                   window's and each workspace's), what the person does to one
│                   workspace, the machine a workspace is on and where its tabs run as
│                   the list of machines has it now, with what a tab there cannot do
│                   yet, the sidebar's groups by machine, a machine's standing with the
│                   list, its header and what the person does on it, the buttons and menu
│                   items that make a workspace on a machine, sidebar views, the line
│                   that says where this Mac's workspaces of the old view went, the note in
│                   place of a terminal while a workspace on a machine has none, the last
│                   screen of a tab that waits for its Mac, dimmed under that note, and the
│                   modifier that lets a row take a tab dragged from the tab strip
├── Attention/      why a tab asks for attention, and its sound: the value, the player protocol,
│                   system player, fake, what keeps a tab that was just heard quiet, and Sounds/,
│                   the sound files that come with the app
├── Catalog/        the catalogs of Zutto Agent in the window, this Mac's and those of the
│                   Macs in the list: the machine a catalog is of, what ties a workspace to
│                   one, the part of the state, the machine's catalog with what is shown of
│                   it, its phase, why its agent was not reached and how that is worded,
│                   when a Mac's agent is tried again by itself and how its tries are
│                   counted, the one driver that waits for it and for a tab (with what
│                   it waits on: the protocol, the system's, fake), a Mac's tabs while
│                   it is not reached and when it is again,
│                   action, effect, reducer with what it hands back, and handler, the
│                   connection to the agent (the protocol, the one on the agent's socket,
│                   the one through `ssh` to a Mac, fake, a line it reads), the handlers
│                   of all machines, a Mac's catalog begun, ended and its old workspaces
│                   set aside, its tabs attached by socket and how many at once, what the tabs
│                   and a workspace's row hand back to be asked for, the window's
│                   workspaces and their tabs as the catalog shows them, what is asked
│                   of the agent, new and closed, changed and moved, with how a move
│                   and a name are worded, when tabs attach, how the window shows a
│                   catalog as the layout keeps it, what its agent tells of the
│                   sessions as the tabs take it, the settings this Mac's agent is
│                   told, the import of Claude Code sessions through this Mac's
│                   agent with its answer, the tabs whose sessions ended and the
│                   one selected, and the note with Retry
├── DaemonClient/   the app's side of Zutto Agent's daemon: asking it (the protocol, the
│                   connection, fake, its error), asking the agent that keeps the catalog
│                   who it is (the protocol, the connection, fake), the copies of the agent and their launch
│                   agents (where a copy of a build is, making a copy and its launch agent's
│                   file, the protocol, the one over `launchctl` with what it finds
│                   besides the copies and the stable link beside them, fake, its
│                   error), taking away old copies and pointing the link (the
│                   protocol, the clean-up, fake), with what decides it as a table, what
│                   "End All Sessions and Quit" leaves to it, with the holders left behind
│                   as a table, the labels of the loaded agents as `launchctl list` says them, the
│                   services of the sessions on this Mac made in one place, whether the
│                   daemon can be used and why not, what finds that out and keeps it, with
│                   the route that decides every step as a table, its situation and its
│                   steps, what watches the standing (protocol, fake), and the part of the
│                   window's state that keeps it: action, effect, reducer, handler. This
│                   Mac's catalog's note says what is wrong. The daemon itself is Zutto
│                   Agent's (see `ZuttoAgent/` below), and what the two say to each other
│                   is the package's (`Daemon/`, see "The session side")
├── Signals/        what the dot on a tab or a workspace says about the program in it: the value,
│                   how each signal looks, the dot
├── ClaudeCode/     what is about Claude Code itself: its logo and where that comes from, and
│                   the session a tab runs: the value with the command that brings it back,
│                   a session that runs anywhere on the Mac and that session as
│                   `claude agents` lists it, where `claude` is found,
│                   the listing protocol, the listing that asks `claude agents --json` and
│                   looks for the session's transcript, fake, and the tracker that decides
│                   when a tab's session is asked for
├── ClaudeImport/   bringing over the Claude Code sessions that run elsewhere: the sheet's state,
│                   action, effect, reducer, the lister that asks Claude Code and can be
│                   stopped, what the sheet is presented from, and the views
├── Closing/        asking before closing a tab or a workspace that is still running something,
│                   and quitting: state, action, effect, reducer, the handler that carries
│                   the effects out, what is closed, the question and its text, the asking
│                   protocol, the answer, the alert, fake, "End All Sessions and Quit" (where
│                   it is, and its steps in the window's state), and what quits the app and takes the
│                   window's answer to it: the protocol, the one for `NSApplication`, fake
├── Commands/       the menu commands, what each sends in the window as it is and which of
│                   them do something there, the keys they are on, how they reach the
│                   window's store, the menu items that only a tab on the relay has, the
│                   one that only a tab on another machine has, the File menu's "Import
│                   Claude Code Sessions…" with why it waits, the Zutto menu's "End All
│                   Sessions and Quit…", and the File menu's list
│                   of machines to make a workspace on
├── Tabs/           a workspace's tabs: model, action, effect, reducer, what the person does to
│                   one tab, the tabs they asked to close, which way a tab's shell runs,
│                   what a tab on the relay records about its terminal view and its
│                   session, where the tab is with them, a tab as
│                   the strip shows it and how a workspace's tabs become that, tab strip
│                   views, and what a dragged tab carries, with its type and the
│                   drag-and-drop modifiers for it
├── Terminal/       terminal sessions (protocol, live, fake), the session of one tab, the shell
│                   of a tab (the protocol, the one its terminal view runs, the one behind
│                   the relay, which can lose its view and get a fresh one), the wait for a
│                   shell's first prompt, the events a terminal reports, the status a
│                   program reports in it and how it is read from SwiftTerm's records and
│                   from the session side's, what a tab's terminal view is, the view that
│                   runs its shell and the one that is fed with bytes, how a view is styled,
│                   what a paste of copied files sends (their escaped paths, as Ghostty),
│                   and the images a paste hands the window for a tab's machine in its place,
│                   the key monitor, the SwiftUI host, the note a detached tab shows in
│                   place of its terminal, the note with Take Back a tab another Zutto
│                   took shows, the note with Start Again a catalog's tab whose session
│                   ended shows, what the session side of a relayed tab is to the
│                   window (the protocol, the fake, and the client that speaks the session
│                   protocol to it, with the listener that reads what comes back and
│                   what the two know about their connection), why a session is gone
│                   and how that is worded, what starts a tab's session and finds it
│                   again (the protocol, the launcher, fake, what has a session's
│                   process started for it: the protocol, the one that starts none on this
│                   Mac, fake; a session's name, the build it belongs to
│                   and where its socket is, what a launch hands back, its error), what
│                   starts a program that
│                   carries the protocol on its standard input and output (its pipes,
│                   the process and how it ended), the app's log as a session's
│                   connection writes to it, where a session runs (this Mac, or a
│                   machine), a session's name on another machine, Remote/, what reaches
│                   a session there: `ssh` as a service (protocol, the system's, fake),
│                   its argument lists and where the socket of a machine's shared
│                   connection is, the lines that keep a pasted image there and remove
│                   it, that connection as a service (protocol, the one over `ssh` with
│                   its gate for each machine and what keeps images there, fake), what starts and finds a
│                   session there (the protocol, the launcher, fake), and how a command
│                   there ended and what that means for a tab. The session side itself is
│                   the package `ZuttoRelay` (see "The session side")
├── Config/         terminal settings: the value, action, effect and reducer for reading
│                   them, the loader protocol, file loader, fake, how
│                   a line of the config and a `theme` setting are read, the table of
│                   every setting Zutto has (`ConfigSetting`, its kinds of value,
│                   `ConfigSetting+All`, `+Looks`) and how values are read through it
│                   (`Config+Reading`), how a colour is written (`ConfigColor`), the
│                   window's size in cells (`WindowGrid`) and a cell's with the font
│                   (`Config+CellSize`), the
│                   settings reference written from the table, the default config,
│                   writing the config through a link (`ConfigFile`) and its error,
│                   what opens it in the person's text editor and the alert when that
│                   fails, where the config,
│                   the themes and `remotes.json` are in Zutto's folder, Themes/, the
│                   themes that come with the app, and Fonts/, the font that comes with it
├── Remotes/        the remote machines the person lists in `remotes.json`: the machine and its
│                   kind (Linux, or a Mac whose agent keeps its workspaces), its ssh
│                   destination and why one is refused, what reading the file gives and what was
│                   ignored in it, the file, an entry of it and why one is no machine, and the
│                   name of a field, as they are written, its error, the loader protocol, file
│                   loader, fake, and the state, action, effect and reducer for reading them,
│                   with the handler that carries the effects out, and what the sidebar
│                   tells of a file that is wrong: the notice, its button and its popover
├── GhosttyImport/  the offer, made once, to copy the person's Ghostty settings: phase, action,
│                   effect, reducer, the handler that carries the effects out, the importer
│                   protocol, file importer with what it writes, fake, the filter that
│                   keeps the settings Zutto has, the summary of what was copied and
│                   left out, the alerts
├── ImagePaste/     an image pasted into a tab on another machine, sent there and pasted as
│                   its path there: the image with its limits and why it was not kept, the
│                   key, what a paste finds on the pasteboard and which pastes send images,
│                   where a tab's images go and what else the window knows of the tab, the
│                   state, action, effect and reducer, the handler that sends them, hands
│                   ⌃V on, pastes their paths and ends a note, and the note over the terminal
├── Search/         finding text in a tab's terminal: the search of a tab, its action, effect and
│                   reducer, the handler that searches once the typing pauses, the find bar
├── Layout/         what is kept between launches: the saved types, a tab's session and what the
│                   person had seen of its program among them, the machine a workspace and
│                   its sessions are on, by name, how a catalog is shown, by its ids, a
│                   layout from before the catalog read without this Mac's sessions, and
│                   their mapping to the state,
│                   the collapsed groups of the sidebar as they are kept,
│                   where the window is with reading and saving (phase, action, effect,
│                   reducer, what it hands the window to do), the handler that carries the
│                   effects out, the store protocol, file store, fake, and what decides
│                   when a layout that changed is saved: the protocol, the delayed save, fake
├── Renaming/       the rename popover shared by workspaces and tabs
└── Helpers/        what belongs to no feature: extensions of standard types, the debouncer, the throttle,
                    the drag-to-reorder wrappers, the short list of what a list had selected (`RecentSelections`), the round glass button, MiddleClick/, middle-button clicks for SwiftUI views,
                    RowPointer/, middle-button clicks anywhere on a list row, ListKeyboard/,
                    keeping a list from taking the keyboard, ProcessRunner/,
                    running a program for what it prints and how it ended, and the gate
                    that lets only so many tasks work at once
```

Beside `Zutto/`, `ZuttoRelay/` is a local Swift package, the session side of a tab on the relay (see "The session side"). It is in the project's tree as `{ "path": "ZuttoRelay" }`, with no entry in `"packages"`, and the targets link its products without naming a package: only a package in the tree has its test target in the schemes. A package that is open as a dependency cannot be opened as part of the tree, so moving from one form to the other needs Xcode quit and `UserInterfaceState.xcuserstate` deleted.

```
ZuttoRelay/
├── Package.swift
├── Sources/
│   ├── ZuttoRelay/             the library: the session side, the protocol, the process
│   ├── ZuttoSession            a link to `ZuttoSession/` beside the package, for Linux
│   └── ZuttoRelayTestSupport/  what the session side's tests share, and the app's tests use
├── Tests/
│   ├── ZuttoRelayTests/        the session side's tests
│   └── XCTMain.swift            the tests' entry point on Linux
├── build.sh, Package.resolved   the Linux build
├── Shims/                       what Swift Testing needs to build for Linux
└── Tools/window.py              plays a window by hand on a Linux machine
```

All of Zutto's code, `Zutto/`, is the `Zutto` target's, the app's, with its resources, and the app's tests import it (`@testable import Zutto`). There is no framework of the app's own and no stub program.

Beside `Zutto/` too, `ZuttoAgent/` holds Zutto Agent, the daemon and the program of a session on a Mac (see "The terminal's session side" in `architecture.md`): `main.swift`, what the program was started to be (`ProgramMode`), what runs it without a window (`BackgroundProgram`), the daemon (`SessionDaemon`, how it listens and what it exits with, how it serves, how it answers one connection, and how it takes the catalog over from an older agent that holds its lock, `SessionDaemon+TakingOver`, asking it with `CatalogHandover`) what it does for whoever asks (`DaemonWork`), the catalog on disk, with the number of its format, and the catalog's lock (`CatalogFile`, `CatalogFileContents`, `CatalogLock`), and the catalog as the daemon serves it on the agent's socket: the lock, the keeper and the socket together (`DaemonCatalog`), how it is opened, lock first (`DaemonCatalog+Opening`), its connections, waited for before the daemon ends after a hand-over (`DaemonCatalog+Connections`), and how it hands the catalog over to a newer agent (`DaemonCatalog+Retiring`), with what it takes (`CatalogServingLimits`), the keeper, which makes one change at a time, through one commit that writes the file before it tells or answers anything, and tells every subscriber, with what a subscriber that comes back missed or a snapshot (`CatalogKeeper`, `CatalogKeeper+Answering`, which counts the answers under way, `CatalogKeeper+Subscribing`), the settings of the Zutto on the Mac kept beside the catalog (`CatalogKeeper+Settings`), the lost sessions it starts again at a real start, one at a time (`CatalogKeeper+Restarting`, with the queue and its pauses, `LostRestarts`), what it does when every session is to end (`CatalogKeeper+Ending`), whoever is told (`CatalogSubscriber`), and one connection to the socket, `hello` first, then its requests in order (`CatalogConnection`, `CatalogConnection+Greeting`), and the holders of the catalog's sessions: what the keeper starts and ends them through (`SessionHolding`), the keeper's part that starts a session's holder after its commit and takes the per-build socket's `start` as a session without a workspace (`CatalogKeeper+Holding`), the agent's holders, started disclaimed, adopted and ended, with what a look asks of them and how one is ended (`Holders`, `Holders+Looking`, `Holders+Ending`), what is known of one socket's holder (`HolderRecord`), the watch for a holder's end (`HolderEndWatch`), the watcher of a holder, which hears what its program reports, its title, whose window shows it and its shell's end, and the holders' part that watches each one that takes it (`HolderStatusWatch`, `Holders+Watching`), the keeper's part that keeps the statuses, titles and windows and tells them, and closes a session whose shell ended by itself (`CatalogKeeper+Statuses`), what runs in the sessions, looked at while anyone subscribes (`CatalogKeeper+Facts`, `SessionFactsWatcher`), what is kept beside the catalog (`SessionReports`), the program in each session as a tracker tells it, written into the catalog, and the line that brings it back (`SessionProgramTracking`, `CatalogKeeper+Tracking`, `SessionLookups`, with Claude Code's, `ClaudeTracking`), the program's sessions that run outside the catalog, for an import, and why they could not be listed (`CatalogKeeper+ClaudeSessions`, `ClaudeTracking+Running`, `ProgramListingFailure`), a short program run within a limit and with nothing left behind (`ProgramOutput`), the changes being answered and the events kept for a subscriber that comes back (`Answering`, `ReplayLog`), and the reconciler, with the facts it reads, its table and whether another copy's daemon is gone (`CatalogReconciler`, `CatalogReconciler+Facts`, `CatalogReconciler+Verdict`, `CatalogReconciler+CopyGone`). It imports neither AppKit nor SwiftUI. Every type in it that the tests compile too (all but `main.swift` and `BackgroundProgram.swift`) states its isolation, `@MainActor` or `nonisolated`, because the tests have no default isolation and must mean the same by it. The `Zutto Agent` target, an app with `LSUIElement`, has it as its folder entry and links `ZuttoRelay`; it has its own bundle identifier for each configuration (`com.secfolder.Zutto.agent`, `com.secfolder.Zutto.debug.agent`), its own version and its own usage texts. The `Zutto` target depends on it and embeds it with a copy phase, "Embed Zutto Agent", in `Contents/Helpers` (`"bundle-base-path": "contents-directory"`, `"relative-path": "Helpers"`, `"code-sign-on-copy": true`). The folder entry is also in `ZuttoTests`, but for `main.swift` and `BackgroundProgram.swift`, so that the tests serve a daemon in their own process. The launch agent's plist is not in the repository: the app writes it beside each copy of the agent it makes (`DaemonCopy`).

Beside `Zutto/` too, `ZuttoSession/` holds `main.swift`, the entry point of `zutto-session`, and the program's log on each system, and nothing else: what the program does is in the library's `Process/`, where tests reach it. Xcode's `zutto-session` target has it as its folder entry and links the library. It is not inside the package, because Xcode cannot open a directory as a package while a folder entry of the project is inside it. The package reaches it through the link `Sources/ZuttoSession`, and has the program as a target of its own only for the Linux build, which `build.sh` asks for with `ZUTTO_LINUX_BUILD`: in Xcode its product would have the name of Xcode's target and be built into the same folder.

`build.sh` builds `zutto-session` for Linux, with the same manifest. The Swift version in it and the version of Swift Testing in the manifest follow Xcode's Swift. It compares what is still said twice with Xcode's project, the Swift settings of the `zutto-session` target and SwiftTerm's revision in each `Package.resolved`, and stops when something differs. A `swift build` on the Mac, without `ZUTTO_LINUX_BUILD`, resolves the package without Swift Testing and drops its pin from `Package.resolved`: that change is not kept.

The app's tests mirror the app's folders under `ZuttoTests/`, and Zutto Agent's tests are in `ZuttoTests/Agent/`. Helpers that several test files share are in `ZuttoTests/Support/`.

## The session side

The library `ZuttoRelay` (`ZuttoRelay/Sources/ZuttoRelay/`) holds the session side of a tab behind the relay: the shell's process and its pty, behind the protocol through which the session knows whatever runs its shell (`ShellRunning`, with `PtyShell` for a real one), the splitter that finds what may be a question, the headless terminal that answers, but leaves to the window's terminal a question asked while that one may still owe an answer, so that a program gets its answers in the order it asked (`RelayScreen+AnswerOrder`), and answers everything while no window's terminal is attached, as before the first one of a session that started its shell by itself, the inbox, the relay's actor, and `RelaySession`, which is all of them together, the choosing of a shell on the machine a session runs on, for a window that leaves it to the session (`HostShell`, with the machine and its account as values), and the log the session side is handed (`SessionLog`), which the server and the transport over descriptors write to. It also holds the paint: the painter that brings a fresh terminal to where the headless one is, the modes it asks the terminal for, what it reads of the rest from SwiftTerm (`TerminalRestorableState`: the character sets, the pending wrap, and each screen's margins, tab stops, saved cursor and kitty keyboard flags, the screen that is not shown too), the paint and its steps as values, and the fingerprint that tells whether a painted terminal ended up there. It is linked into three programs: the app; Zutto Agent, which on a Mac is the program of a session and of the daemon that starts sessions (`Zutto Agent session`, `Zutto Agent daemon`); and `zutto-session`, the tool that holds the shell of a tab on a Linux machine, and that tests start. The tool is not inside Zutto.app: a session on a Mac is Zutto Agent's program. The app with its window uses its values, the protocol, the transport, the socket, `SessionProgram` and `ShellPty` for a tab whose view runs its shell; the rest runs in a session's process, and in the app with its window only under tests. Being a module of its own keeps it apart from the app: the compiler refuses a type of the app there, and the app sees only what is `public`, which is what the app uses and no more. Its tests reach the rest with `@testable import`. And it keeps to these rules:

- It imports Foundation, Synchronization and SwiftTerm, and Dispatch where a source is made. No AppKit, no SwiftUI. It has no `#if` and names no system's module outside `Process/Platform/` and `Daemon/`: it builds for Linux, without `Daemon/` (below).
- It uses no type of the app: no workspace, tab, config, store or view. What goes in and comes out are bytes and its own values (`TerminalSize`, `WindowColors` and the `WindowColor` it is made of, `RelayOutput`, `RelayPaint`, `RelayProgramStatus`, `ShellProcesses`). Nothing that goes in or comes out is a type of SwiftTerm's. The values that are written into a message are `Codable`, each with its names in a message written out (`CodingKeys`), and an enum that travels has its names in a message as raw values, so that renaming a property or a case cannot change them.
- Everything in it is `nonisolated`: the package has no default isolation, and its types say so as well. Nothing there runs on the main actor, and nothing there says anything to the person: a text for them is worded on the side with the window.
- The side with the window depends on it, never the other way round. `ShellRelaying`, the protocol through which `RelayedShell` knows the session side, is declared on the side with the window, in `Terminal/`, with its fake and the client (`SessionClient`). The extension that makes `RelaySession` conform, which only tests use, is in `ZuttoTests/Support/`. `DirectShell` also uses `ShellPty`, for the pty its own view holds.

`Wire/` holds the session protocol, which is what the window and the session side say to each other once they are apart: the frames and the reader that finds them, the messages of both directions as values with how each travels, the hello and the emulator's identity, what the two sides agree on and the features they name, the bounds of the numbers a peer may send, the transport, and the server, an actor that serves one window after another, tells what happens to it, reads a window's requests and calls `RelaySession` with them, and says in a log it is handed (`SessionLog`) how a connection went, with its watchers, which are told what the program reports, the title, whose window is there and the shell's end (`SessionServer+Watching`), and the line it types into a shell it started by itself once that shows its prompt (`SessionServer+Typing`). It keeps to the rules above, and to these:

- Its own files import Foundation and SwiftTerm, and neither Darwin nor `os`, because the protocol has to build for Linux too.
- A frame of a kind or on a channel that is not known, and a message of a type that is not known, is skipped and not an error, and so is a field or a name inside a message: a newer peer can say something new.
- A number a peer sends is checked where the message is read, before it is used (`WireLimits`).

`Process/` holds what makes the session side a process: the transport over two file descriptors or one socket with its send queue, what is set on a descriptor, what says when one can be read or written, the socket's address, its peer and its errors, the folder a named session's socket is in and what holds it against the system's cleaner, the listener, which program becomes a session and how it is asked (`SessionProgram`), what a session program is asked to do, starting a session cut loose from whoever asked, on macOS disclaimed when asked, so that it answers for itself to the system's privacy, with whether the system took it (`Platform+DarwinResponsibility`), the line it says when it listens, what a session that is served is made of, what happens to it, how long it waits and when it is done, waiting with a limit, which process a session is and ending it by that process, taking the protocol off the standard descriptors, signals as a stream, what the machine a session's process runs on is, read from the system, what the program exits with as numbers that keep their meaning (`SessionExitStatus`), and `SessionProcess`, which serves one window after another until the session is done, passes bytes between its standard descriptors and a socket, or tells the session behind a socket to end. `Platform/` there holds what macOS and Linux do differently, each system's in files of its own, extensions of `Platform`, each `nonisolated` itself, and the two forms of `DescriptorWatch`, and is the only place that knows which system it is. The app uses the transport, the descriptor flags and the socket, for its end of a connection and to end a session by its process, the exit statuses, to tell what a command on another machine came to and what a daemon's answer means, and `SessionProgram`, to say which program a session is. A holder of the catalog's starts its shell by itself, before it says that it listens, as its command line says after `--ready-fd` (`HolderShell`, with the terminal's variables the window sets too, `TerminalVariables`). Zutto Agent uses `SessionProcess`, the starter, the listener and the signals: the daemon listens as a session does.

`Daemon/` holds what Zutto Agent's daemon and the app say to each other, so that a program other than the app can be the daemon and speak it: what the daemon is asked and answers (`DaemonRequest`, `DaemonReply`) and the line they are written as, with the reader of many lines on one connection, whose limit grows after the hello and which can give up a peer that sends far more than is read (`DaemonLineReader`), the hello, Zutto Agent as a program (`DaemonProgram`: where it is in the app, and the words that start it), which build a bundle is (`ProgramBuild`, its cdhash, read with `Security`), where the daemon of a build listens (`DaemonSocket`), Zutto's build and what is named after it (`SessionBuild`), what the system says of the processes (`ProgramProcesses`: which run a program as a session, what a process was started with, whether any runs from a folder, which counts as yes when the system cannot say, and a path with its links followed), a process that serves a session's socket, with its start and its program, and the list of those in a folder, which is none when the system cannot say (`HolderProcess`), the stable link through which Zutto on another Mac reaches the agent, with how the program finds its copy's build through it (`StableLink`), the launch agent that starts the keeper's copy at login (`LoginJob`), what runs in a terminal read from outside the process that holds it, and a process's parent (`ProcessFacts`), Claude Code as Zutto tells it apart and asks it, with where `claude` is looked for and the sessions it lists as running in a terminal (`ClaudeCodeProgram`, `ClaudeCodeProgram+Finding`, `ClaudeCodeProgram+Running`), `connect`'s bridge to the agent's socket (`AgentBridge`), and the log of the programs without a window. Its `Catalog/` holds, as values, the catalog that Zutto Agent keeps of a Mac's sessions (0.6): the catalog with its id, its workspaces and sessions with the Claude Code session in one, what is asked on the agent's socket and what is told to whoever subscribed, each with its words and a value of each kind in an extension of its own (`CatalogRequest`, `CatalogEvent`), and what is answered (`CatalogReply`), what is told and not kept (`CatalogFacts`, `CatalogProgramStatus`), the settings of the Zutto on the agent's Mac (`CatalogSettings`), a Claude Code session that runs outside the catalog, for an import (`CatalogClaudeSession`), the versions two ends speak (`CatalogVersion`), how much a Zutto may put into it (`CatalogLimits`), applying a request, all of it or nothing, with one event and one revision for each change (`Catalog+Applying`, a file for workspaces and one for sessions), what the agent changes by itself, each change with its event (`Catalog+Keeping`), following the events as a subscriber does (`Catalog+Following`), and where the catalog, its lock and the agent's socket are (`CatalogPlace`, `AgentSocket`). A session's socket is named as every session's is (`SessionFolder.socket(named:in:)`). It is macOS's alone: it imports Darwin, Security and `os`, and `Package.swift` leaves it out of the Linux build, with its tests and the test support's `Daemon/`. Its values that travel keep to the rules of the protocol: a field or an `ask` that is not known is skipped or refused, never an error, because a daemon outlives the app that installed it.

What follows keeps its meaning for good, because an older daemon and its copy outlive the app, and a newer app finds and asks them; it is changed only by adding to it:

- **Where a copy is**: `~/Library/Application Support/Zutto/Agents/<build>/` (`Zutto.debug/` for a debug build), the build being the agent bundle's cdhash in lowercase hexadecimal (`ProgramBuild`), with `Zutto Agent.app` and `<label>.plist` in it. A folder there whose name begins with a dot is a copy being made.
- **The label**: `com.secfolder.Zutto.agent.<build>`, `com.secfolder.Zutto.debug.agent.<build>` for a debug build, in the person's login session (`gui/<uid>`).
- **The login job** (0.6, step 11b): `~/Library/LaunchAgents/<label>.plist`, the plist beside the copy that keeps the catalog, copied as it is by that copy's agent once it serves the catalog; every other file there whose name begins with the build's label before `<build>` is removed then, so that one copy starts at login. The app removes them all at its launch while `background-sessions` is off, and a copy's with the copy, the files alone (`LoginJob`).
- **The settings** (0.6, step 11b): `settings.json` beside `catalog.json` (`CatalogPlace.settings`), one JSON object, only ever added to: `resume_claude`, whether a restarted session's new shell is typed the line that brings Claude Code back. A key that is missing is on, a file that is missing or cannot be read is all on and is written anew at the next tell that changes something; a tell is merged into the object, so a key an agent does not know stays.
- **The socket**: `<the user's temporary folder>/zutto/daemon-<the first 16 hexadecimal digits of the build>`, `zutto-debug/` for a debug build (`DaemonSocket`).
- **The protocol**: one line of JSON each way, one question to a connection. `hello` is answered with `daemon`, the version of what the daemon speaks (2 knows `sessions`), `build`, `pid`, and `executable`, which is for the log alone: the app goes by `build`. `start` with `socket` is answered with `status` and `pid`; an agent from 0.6's last step on answers it with 69 (`SessionExitStatus.noSession`, a session that could not be started) and starts nothing, as its sessions are its catalog's alone (an agent of 0.6's earlier steps answered 65, 74 or 69 for what its catalog would not take). `sessions` is answered with how many processes, but the daemon, run the daemon's own program (not another copy's holders it adopted, so the copy that keeps the catalog is never judged by it), its links followed, with `session serve` after it: an app removes a copy whose daemon says 0. An `ask` that is not known is answered with status 64, a field that is not known is skipped. A newer app asks an older daemon only `hello` and `sessions`.
- **The catalog** (0.6). The socket `<the user's temporary folder>/zutto/agent` (`zutto-debug/`), beside the daemons' per-build sockets, is listened on by whoever holds the lock, an exclusive `flock` on `~/Library/Application Support/Zutto/Catalog/lock` (`Zutto.debug/`; `CatalogLock` in `ZuttoAgent/`). Beside it is `catalog.json`, one line `{"format":1,"id":…,"revision":…,"sessions":[…],"workspaces":[…]}`, and the one before it as `catalog.json.old` (`CatalogFile` in `ZuttoAgent/`); an agent that cannot read the file or does not know its format never writes over it, and a field the file keeps that an older agent would drop comes with a new `format`. The catalog's `id` is a UUID made with it. One line of JSON for each message, many to a connection: up to 4096 bytes until the `hello`, up to 1 MiB after it, the agent's lines as an asker's; a longer one is refused with 64 and closes the connection. The first line is `hello` with a version, within 5 seconds of the connection: a client says it at once, also over `ssh`. Anything else is refused with 64 and the connection closed, a `hello` without a version too, on purpose, and so is a `hello` with no version in common, whose reply has the agent's versions. A reply to `hello` carries its `id` when it has one. `hello` is `{"ask":"hello","min_version":1,"version":1}`, answered with `daemon` 3, `build`, `pid`, `executable`, `agent`, `catalog` (`version`, `min_version`) and `catalog_id`; the two speak the lower `version` when it is at least both `min_version`s. Every other request has `ask` and `id`, which its reply repeats with `status` (a client may use ids below 1 for its own asks, as a window's heartbeat `ping` takes -1, and ids from 1 up for what it asks for the person): 0, 64 for what is not known or cannot be read, 65 for what does not fit the catalog, a name, symbol or colour over 256 bytes, a directory over 1024, a 129th workspace or a 257th session among them, so that a snapshot always fits its line, 74 for a change the catalog's file did not take, which is then not made. Changes are made one at a time, and a connection's requests are answered in order; what a change makes the agent tell reaches every subscriber, the asker too if it subscribed, before the asker's reply. The asks are `list`, `subscribe` (`since`, and `catalog_id`: the changes after `since` are replayed when the agent still has them, followed by `status` and `facts`; another catalog's id, none, `since` 0, a revision the agent does not have yet or one older than what it kept is answered with a snapshot, followed by `facts`), `ping`, `end` (with `all`: every workspace and session is closed in one commit, `create` and `restart` of a session are refused with 65 until the answer, every holder is ended, also one being started, the login jobs go, and the answer comes once every holder is gone, or 75 when what runs cannot be told; one `session` alone is refused with 64) and `retire` (`agent` and `installed`: only an agent that comes after this one in `AgentOrder`, the higher build number, and of two with the same number the copy installed later, takes the catalog over, others get 65; `hello`'s reply says `agent` and `installed` too, `installed` being when the copy's folder was made, in microseconds since 1970. The asking agent's `hello` is pinned for good to `{"ask":"hello","min_version":1,"version":1}`, whatever the two speak otherwise. The agent that hands over removes its socket first, so that the agent's socket is not there during a hand-over; it refuses every change and a second `retire` with the status for handing over, 76, which is that alone (the per-build socket's `start` gets 69 as always); it answers what was asked before, a while at most, tells every subscriber `retiring`, lets the lock go, answers `retire`, waits a while for what its connections were sent to leave, and exits with 0. A client may read the end of its connection without `retiring`, and takes it as `retiring`: it subscribes again to the agent that answers next, with the revision it had, the same `catalog_id`, the revisions going on, and expects a snapshot, as the agent keeps its events in memory), and the changes `create`, `rename`, `set` (of a workspace: what it carries changes, `clear` names what goes back to none, an empty name, symbol or colour is none), `move` (`index`), `close` (of a workspace with `only_if_empty` true: only when it has no session, and otherwise done with no event) and `restart`, each naming a `workspace` or a `session` by its id, a UUID as uppercase text that a Zutto makes; a session's is its socket's name. A change made again is done with no event: a `create` of what is there, a `close` of what is gone, a `restart` of what runs, a change to what something is already. A session that is `running` has a holder whose shell runs: the agent starts it with the holder, and a client sends a catalog's holder no `start`, and only connects to it as a window does. A session's `create` and `restart` are answered once its holder listens, so a `ping` can wait up to 5 seconds for each `create` or `restart` before it on the same connection; `session_added` and `session_restarted` are told before that, and a client that attaches at once retries until the holder listens. A holder that does not start is answered with the starter's status (69, 70, 71, 73, 75) after the `session_ended` it leads to, or as done when a holder serves the session after all. A session's `close` ends its holder. A new field may come in any version; a new noun for a request to name comes with a new `version`. An event has `event` and, when it changes the catalog, `revision`, one more than the last, and the whole workspace or session as it is after it: `snapshot` (the current `revision`, `catalog_id`, `workspaces`, `sessions`, `statuses`, `titles`, `windows`), `workspace_added`, `workspace_changed`, `workspace_moved`, `workspace_closed`, `session_added`, `session_changed`, `session_moved`, `session_ended`, `session_restarted`, `session_closed`, and without a revision `retiring`, `facts` and `status`. A session's `state` is `running` or `ended`, and an ended one may say why in `end_reason`: `lost` (its holder ended without its shell ending by itself: killed, crashed, the Mac shut down), `exited` (its shell ended by itself with a status, within a second of its start) or `asked` (an `end`); a shell that ended by itself later closes its session (`session_closed`), decided once the holder's watch said all it heard, and nothing is closed by an agent that got SIGTERM, as it commits nothing any more. A `restart` may carry `resume: false`, sent by a Zutto before 0.6's step 11b whose setting `tab-restore-claude-code-session` is off: the new shell is then typed nothing; without it, what the Mac's settings say (`settings.json`, below). `claude_sessions` (an import; an older agent refuses it with 64, which the window says) is answered with `claude_sessions`, at most 64 Claude Code sessions that run on the agent's Mac in a terminal outside the catalog, each once: none in the process tree of a holder in the sessions' folder, known to the agent or not (Claude Code in tmux or screen started from a tab runs under that server and is listed), none whose id a session of the catalog has, none whose process is gone or started after the session did; each with `id` (a UUID in lowercase), `directory` (at most 1024 bytes, or the session is left out), `pid`, and `name`, `state` (`busy`, `idle`, at most 16 bytes), `started_at` (milliseconds since 1970) and `has_conversation` (whether its transcript is there), these four left out when not known; or with 69 when no `claude` is found (its message names the folders looked in), or 75 when none could be run, answered in time or printed what can be read; it is answered within a few seconds, as it holds the connection's later requests up, changes nothing and makes no event. A session's `create` may carry `claude` (`id`, a UUID, else refused with 64, kept in lowercase, and `name`, cut to 256 bytes; a `config_folder` is not taken): the agent writes it into the session and types the line that resumes it into its first shell, or starts Claude Code anew when the session has no conversation, whatever the settings say, and types nothing when the directory is not there (the shell starts at home); one whose id a session of the catalog has already does not fit (65), and a window then closes the workspace it made for it while it is empty. `settings` (0.6, step 11b; an older agent refuses it with 64, which the window ignores) carries `settings`, an object of what the Zutto on the agent's own Mac tells of its settings, sent at every connection, as id -2, and when its config changes; it is answered 0, or 74 when it could not be written, and makes no revision and no event. At a real start, not at a hand-over, the agent starts again by itself, one at a time, every session ended as `lost`, telling `session_restarted` once each holder listens. In a `snapshot` a session that `statuses` does not name reported nothing, one `titles` does not name has no title, and one `windows` does not name is not known to be shown or not (an older holder, or one not watched now), as also in the `status` event after a replay; in a `status` event (`statuses`, `titles`, `windows`) one it does not name is as it was, one with `[]` reported nothing any more, one with `""` has no title any more, and `windows` names the Zutto whose window shows the session, `""` once none has for a few seconds or its holder ended; each session in `facts` has its facts whole (`directory`, `executable`, `pid` of the program in front, `at_prompt`, each left out when not known, the paths at most 1024 bytes); after a `subscribe` that replays changes, a `status` and a `facts` event name every session, and after a snapshot a `facts` event does. A field, an event or a word that is not known is skipped. Each line is in the example tests (`CatalogRequestExamplesTests`, `CatalogEventExamplesTests`).
- **The link** (0.6): `~/Library/Application Support/Zutto/bin/zutto-session` (`Zutto.debug/`), a symbolic link to the program of the copy that keeps the catalog, run through `ssh` with `connect` (the agent's socket on its standard input and output; 0 when the input ended first, and the agent then closed or did not within 30 seconds; 64 with a terminal on its streams; 69 when there is no agent, nobody listening and the lock free for a second after it was last seen held, also a daemon that runs and could not open its catalog; 71 for what cannot be connected to, descriptors that cannot be set up, or a bundle that cannot be read through the link; 75 when the lock is held and nobody answered for 30 seconds; 76 when the agent ended the connection first, for any reason: `retiring`, its end, a `hello` too late or refused, a reader too slow — the client reads the last line before the end and connects again a limited number of times; 77 for another user's socket) or `attach <absolute path of a session's socket>` (the session's `connect`, with its statuses, 0 whichever side ended). A missing or dangling link is the shell's 127: Zutto is not installed there, or not launched since.
- **The session protocol** on a session's socket (`Wire/`), with its own rules.
- **Watchers** (`watch-1`, 0.6): a connection whose `hello` names `watch-1`, when the session names it too, is a watcher. It replaces nobody, counts for nothing in how long the session lives, and only its `close` is read; a window replaces the one before at its `hello`, not when it connects, and the session then has a window all along (a session whose shell ended is not ended by the newcomer), and a connection that says no `hello` within 5 seconds is ended (at most 8 wait at once). A window's `hello` may name its Zutto (`zutto`, additive, the same for every window of one run of the app; empty, or longer than 96 bytes, counts as none) and say `keep_others: true` (additive): then the session refuses it, with `closed` `replaced` as a window that was replaced, the one there staying, while the window there is another Zutto's or one that named none; a session that does not know the key takes the window as before. A watcher is told, right after the session's `hello`, `program_status` (even empty), `window` (`zutto`: the window's, `window-<n>` for one that named none, `""` for none; a reader that does not know it skips it, as any unknown type), `title` when there is one and the shell's end (`exited`, `failed_to_start`) when it came, then each change, the title at most once a second (the last one wins), before the window has it. The agent dials a holder with the oldest version of the protocol any holder it watches may speak, so that a later agent still watches the holders of an earlier one.
- **What the agent keeps of a report**: at most 4 status records a session, each `id`, `state` and `app` at most 16 bytes, a title at most 96, none with control characters (`CatalogLimits.kept`), so that the fullest snapshot fits its line (tested).

How a daemon starts the sessions of its copy, `session serve <socket> --ready-fd N` and the line a session says on that descriptor, is not in it: only the daemon of the same copy runs it. One word of it is: `--watchable` right after `--ready-fd N`, before `--shell`, says only that the holder may be dialled without taking its window from it (it takes watchers, `watch-1`); a newer daemon that adopts the holder dials it only then, and what else a holder can do is said in its `hello`, never by another word.

The session side's tests are the package's test target, `ZuttoRelayTests`, in `ZuttoRelay/Tests/ZuttoRelayTests/`, those of the protocol in its `Wire/`, those of the process in its `Process/`, those of the daemon's values in its `Daemon/`, with the catalog's bench (`CatalogBench`), a catalog to change that checks every change against a subscriber that follows its events. Both shared schemes run them beside `ZuttoTests`, outside any app: a test that starts `zutto-session` finds it beside the app the tests run in or beside the tests' bundle, where Xcode builds its target, or where `ZUTTO_SESSION_TOOL` says. The `ZuttoTests` target depends on the tool's target for that; the app's does not. The tests of the side with the window, the client and the launcher of `zutto-session` among them, are in `ZuttoTests/Terminal/`. A test of the session side plays the shell: it hands the session a shell that starts nothing and records what it is told (`FakeShell`), puts into the session's inbox what a shell would print, and says what the shell's processes are. What the session side's tests share is the library `ZuttoRelayTestSupport`, which `ZuttoTests` links too: a module of its own, it cannot name a type of the app. A test file imports both modules with `@testable import`.

## Helpers

A file that belongs to no feature goes to `Zutto/Helpers/`: an extension of a type Zutto does not own (`Array+Identifiable.swift`, `Optional+Is.swift`), or a tool that knows nothing about workspaces, tabs or terminals (`Debouncer.swift`). Helper files that belong together get a folder inside it, as `MiddleClick/` has. No Swift file stays at the root of `Zutto/`.

An extension that is about one feature stays with that feature, even when the type is a standard one: `Bool+SidebarVisibility.swift` is in `Window/`.

## Samples

Ready-made values for previews and tests live beside the model, in `Type+Samples.swift`: `Workspace.sample(tabs:selected:)` is in `Workspaces/Workspace+Samples.swift`. A preview or a test that needs a workspace takes it from there and does not build one by hand. Like the fakes, a samples file is not wrapped in `#if DEBUG`: previews are compiled in release builds too.

What only tests need is in `ZuttoTests/Support/`: `tabID`, `WorkspacesState.sample(ids:selection:)`, `TemporaryFolder`, with a short one under `/tmp` for sessions' sockets, `expect`, `isToldOfChange`, `ViewlessTerminal`, a SwiftTerm terminal without a view for tests that paint one terminal into another and compare the two, and for the session side and its protocol `FakeShell`, which is there and not beside `ShellRunning` so that `zutto-session` does not carry it, `WirePeer`, which plays one end of a connection by hand, `ChoppedTransport`, which cuts what is sent into small pieces, `MemoryPipeEnd`, a pipe in memory between two ends of the protocol, `ToolSessionStarter`, which runs a session program's `start` for a test's launcher, `SessionProgram.agentInThisApp`, the agent inside the app the tests run in as a session's program, the per-build socket's `start` asked by hand (`SessionDaemonConnection+Start`), `SessionClient.inApp()`, a client with a session inside the test's process, which ends with its window, as `SessionServer.servingOneWindow` has a server do, `ServedCatalog`, a daemon that serves the catalog in the test's own process, `LostSessionsCatalog`, one with sessions ended for given reasons, `FakeHolding`, holders for it that start nothing and can hold a start, `SessionSandbox`, which gives a test a folder for real sessions and ends them afterwards, whichever of the two programs they are and never the test's own process, with a launcher as the app has one, Zutto Agent's program in a mode and a daemon of the test's own, each in a file of its own, `ToolRun`, running `zutto-session` to its end, `SystemByHand`, what a test asks each system in its own way, a file for each, `DescriptorPipes`, real pipes, pairs of connected sockets and what a test does to a descriptor by hand, `SocketByHand`, what a test does to a session's socket by hand, `Collected`, which keeps what is handed over on any thread, `Wiring`, the ways a test connects the two ends, `SeenOutputs`, which reads what a session side has for the window, `LogLines`, which keeps what the session side wrote to its log, `Flag`, which one thread raises and another looks at, `LinkRun`, which runs Zutto Agent's program through a stable link a test made, as `ssh` does on another Mac, `LocalToolSSH`, which stands in for `ssh` by running the session program on the test's own Mac, so that the launcher of sessions on other machines is tested against real sessions, `LinkSSH`, which stands in for `ssh` to a Mac by running the agent's program through a test's link, against a daemon of the test's, `OnThisMac`, the short ways a test says that a tab is on this Mac, where the app's code says it in full, and samples of the values that travel, each in its `Type+Samples.swift` (`WindowColors.sample`, `WireHello.sample`, `ShellStart.sample`, `TerminalSize.sample`, `RelayPaint.sample`, `HostMachine.sample`), and in its `Daemon/`, which the Linux build leaves out, the catalog's samples with their lines (`CatalogSamples`), which the package's tests and `CatalogFileTests` share, and `CatalogPeer`, which plays a Zutto on the agent's socket. Of these, `tabID`, `WorkspacesState.sample(ids:selection:)`, `expect`, `isToldOfChange`, `SessionClient.inApp()`, `SeenOutputs`, `LocalToolSSH`, `LinkSSH`, `LinkRun`, `OnThisMac`, `DaemonReadinessTesting`, what the tests of the daemon's readiness share, `ServedCatalog`, `FakeHolding`, and the sandbox's launcher, agent program and daemon name a type of the app and are in `ZuttoTests/Support/` itself, with the extension that makes `RelaySession` a `ShellRelaying`. The rest is in the package, in the library `ZuttoRelayTestSupport` (`ZuttoRelay/Sources/ZuttoRelayTestSupport/`).

## Store pieces

The store pieces of a feature (see `architecture.md`) are named after the feature and each gets its own file:

```
Workspaces/
├── Workspace.swift            model
├── WorkspacesState.swift
├── WorkspacesAction.swift
├── WorkspacesEffect.swift     once the feature has side effects
├── WorkspacesReducer.swift
├── WorkspacesStore.swift
├── WorkspaceSidebar.swift     views
├── WorkspaceRow.swift
└── WorkspaceView.swift
```

## New files

Create a new file directly in the folder it belongs to. When a new feature starts, create its folder with the first file.

The Xcode project uses a folder-synced group, so adding, moving or deleting files on disk is enough; the project file needs no edit. A file added to `ZuttoAgent/` is in the agent and in the tests both; one that the tests must not compile, as a second entry point, goes into the tests' `exclusions` of that folder entry.

A file added under one of the package's targets in `ZuttoRelay/Sources/` or `ZuttoRelay/Tests/` is in that target, as SwiftPM finds it; the project file needs no edit. What the app uses of a new declaration of the library is made `public`, and nothing more. A file added to `ZuttoSession/` is in Xcode's `zutto-session` target, and through the link in the package's program for Linux. AppKit and SwiftUI would build in the package on macOS: the rule in "The session side" keeps them out, and the Linux build does. Xcode builds nothing for Linux, so a change under `ZuttoRelay/` or `ZuttoSession/` is built and tested for Linux before it is merged: `ZuttoRelay/build.sh x86_64 --tests`, then manual case U-2.

The Swift settings, the deployment target, the versions, the signing style and the team are the project's, in `project.xcproj`'s own `build-settings`, and every target has them from there; a target writes out only what is its own. `Zutto`, the app, and `Zutto Agent` each add the default isolation, `MainActor`; the tests add none. The package's Swift settings are the app's, in `Package.swift`, without its default isolation. The `zutto-session` target has the deployment target from the project, and writes the Swift settings out a second time, the app's default isolation with them, so that its two files mean what the package's program means on Linux: `build.sh` reads them from the tool's target and stops when they differ from what `Package.swift` repeats. A change to a Swift setting of the project or of the app is made on the agent and the tool too, and in `Package.swift`. Its bundle identifier differs between Debug and Release as the app's does.

The texts macOS shows when a program in a tab asks for something Zutto is asked about (`NS…UsageDescription`) are `INFOPLIST_KEY_…` build settings of the `Zutto` target, each beginning "A program running in Zutto would like to", and the entitlements a release build needs for them are build settings too (`ENABLE_RESOURCE_ACCESS_…`, `AUTOMATION_APPLE_EVENTS`). A test reads them from the built app. A program in a session the daemon started asks as Zutto Agent, so the `Zutto Agent` target has texts and entitlements of its own, each text beginning "A program running in a Zutto tab wants to".

One file in `Zutto/` is the exception: `Zutto/Info.plist`. It holds only what the generated Info.plist cannot: the exported type of a dragged tab (`com.secfolder.Zutto.tab`, see `Tabs/UTType+ZuttoTab.swift`), and `ATSApplicationFontsPath`, which makes the font in `Config/Fonts/` available to the app. The `INFOPLIST_FILE` build setting points to it, and the `Zutto` folder entry in `project.xcproj` excludes it from the app's membership with `membership-exceptions`, so that it is not also copied in as a resource.
