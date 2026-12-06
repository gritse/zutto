# Project structure

## One view per file

Every view gets its own file, named after the type. This covers SwiftUI views, shapes, `NSViewRepresentable` wrappers and `NSView` subclasses. Do not put a second view in an existing view's file, even a small private helper.

Model types follow the same rule: one type per file.

## Feature folders

Files that belong to one logical group live in a folder named after it, under `Hangar/`. A feature's model and store types go in the same folder as its views.

```
Hangar/
├── App/            the app itself: the entry point, which decides what the program was started
│                   to be, the modes it has beside being the app, what runs a mode without a
│                   window, the app's own program as a session's, the log of a mode, the
│                   app delegate, the services it hands the window's store, and where the
│                   app keeps its files
├── Window/         the window's root view and the guard that asks before the window closes
├── Workspaces/     the window's state: model, state, action, effect, reducer, store, the parts
│                   of the state the views read and bind to, what the person does to one
│                   workspace, the machine a workspace is on and where its tabs run as
│                   the list of machines has it now, with what a tab there cannot do
│                   yet, the sidebar's groups by machine, a machine's standing with the
│                   list, its header and what the person does on it, the buttons and menu
│                   items that make a workspace on a machine, sidebar views, the note in
│                   place of a terminal while a workspace on a machine has none, and the
│                   modifier that lets a row take a tab dragged from the tab strip
├── Attention/      why a tab asks for attention, and its sound: the value, the player protocol,
│                   system player, fake, what keeps a tab that was just heard quiet, and Sounds/,
│                   the sound files that come with the app
├── Daemon/         Hangar's daemon on this Mac, and nothing but what runs in its process or is
│                   spoken by both sides: the daemon, how it serves and how it answers one
│                   connection, what it is asked and answers, as lines, where it listens,
│                   which build a program is, and a build's daemon: its launch agent's
│                   label and its socket, worked out in one place
├── DaemonClient/   the app's side of the daemon: asking it (the protocol, the connection,
│                   fake, its error, its hello), the launch agent (its status, its error,
│                   the protocol, the system's, fake), who starts the sessions and why not
│                   the daemon, what finds that out and keeps it, with the route that
│                   decides every step as a table, its situation and its steps, what has
│                   sessions started by the daemon or by the app, what watches the
│                   standing (protocol, fake), and the part of the window's state that
│                   tells it: action, effect, reducer, handler, the notice with its text,
│                   its button and its popover, and whether the daemon's program is this
│                   app's file (protocol, the system's, fake). The `agent` mode uses the
│                   launch-agent service here, whose files import neither AppKit nor
│                   SwiftUI
├── Signals/        what the dot on a tab or a workspace says about the program in it: the value,
│                   how each signal looks, the dot
├── ClaudeCode/     what is about Claude Code itself: its logo and where that comes from, and
│                   the session a tab runs: the value with the command that brings it back,
│                   a session that runs anywhere on the Mac, where `claude` is found,
│                   the listing protocol, the listing that asks `claude agents --json` and
│                   looks for the session's transcript, fake, and the tracker that decides
│                   when a tab's session is asked for
├── ClaudeImport/   bringing over the Claude Code sessions that run elsewhere: the sheet's state,
│                   action, effect, reducer, the lister that asks Claude Code and can be
│                   stopped, what the sheet is presented from, and the views
├── Closing/        asking before closing a tab or a workspace that is still running something,
│                   and quitting: state, action, effect, reducer, the handler that carries
│                   the effects out, what is closed, the question and its text, the asking
│                   protocol, the alert, fake, and what quits the app and takes the
│                   window's answer to it: the protocol, the one for `NSApplication`, fake
├── Commands/       the menu commands, what each sends in the window as it is and which of
│                   them do something there, the keys they are on, how they reach the
│                   window's store, the menu items that only a tab on the relay has, the
│                   one that only a tab on another machine has, and the File menu's list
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
│                   the key monitor, the SwiftUI host, the note a detached tab shows in
│                   place of its terminal, what the session side of a relayed tab is to the
│                   window (the protocol, the fake, and the client that speaks the session
│                   protocol to it, with the listener that reads what comes back and
│                   what the two know about their connection), why a session is gone
│                   and how that is worded, what starts a tab's session and finds it
│                   again (the protocol, the launcher, fake, what has a session's
│                   process started for it: the protocol, the one that runs a session
│                   program's `start`, fake; a session's name, the build it belongs to
│                   and where its socket is, what a launch hands back, its error), what
│                   starts a program that
│                   carries the protocol on its standard input and output (its pipes,
│                   the process and how it ended), the app's log as a session's
│                   connection writes to it, where a session runs (this Mac, or a
│                   machine), what has the system ask about the local network once
│                   (protocol, the one that browses, fake), a session's name on another
│                   machine, Remote/, what reaches
│                   a session there: `ssh` as a service (protocol, the system's, fake),
│                   its argument lists and where the socket of a machine's shared
│                   connection is, that connection as a service (protocol, the one over
│                   `ssh` with its gate for each machine, fake), what starts and finds a
│                   session there (the protocol, the launcher, fake), and how a command
│                   there ended and what that means for a tab. The session side itself is
│                   the package `HangarRelay` (see "The session side")
├── Config/         terminal settings: the value, action, effect and reducer for reading
│                   them, the loader protocol, file loader, fake, how
│                   a line of the config and a `theme` setting are read, where the config,
│                   the themes and `remotes.json` are in Hangar's folder, Themes/, the
│                   themes that come with the app, and Fonts/, the font that comes with it
├── Remotes/        the remote machines the person lists in `remotes.json`: the machine, its ssh
│                   destination and why one is refused, what reading the file gives and what was
│                   ignored in it, the file, an entry of it and why one is no machine, and the
│                   name of a field, as they are written, its error, the loader protocol, file
│                   loader, fake, and the state, action, effect and reducer for reading them,
│                   with the handler that carries the effects out, and what the sidebar
│                   tells of a file that is wrong: the notice, its button and its popover
├── GhosttyImport/  the offer, made once, to copy the person's Ghostty settings: phase, action,
│                   effect, reducer, the handler that carries the effects out, the importer
│                   protocol, file importer, fake, the alerts
├── Search/         finding text in a tab's terminal: the search of a tab, its action, effect and
│                   reducer, the handler that searches once the typing pauses, the find bar
├── Layout/         what is kept between launches: the saved types, a tab's session and what the
│                   person had seen of its program among them, the machine a workspace and
│                   its sessions are on, by name, and their mapping to the state,
│                   the collapsed groups of the sidebar as they are kept,
│                   where the window is with reading and saving (phase, action, effect,
│                   reducer, what it hands the window to do), the handler that carries the
│                   effects out, the store protocol, file store, fake, and what decides
│                   when a layout that changed is saved: the protocol, the delayed save, fake
├── Renaming/       the rename popover shared by workspaces and tabs
└── Helpers/        what belongs to no feature: extensions of standard types, the debouncer, the throttle,
                    the drag-to-reorder wrappers, the round glass button, MiddleClick/, middle-button clicks for SwiftUI views,
                    RowPointer/, middle-button clicks anywhere on a list row, ListKeyboard/,
                    keeping a list from taking the keyboard, ProcessRunner/,
                    running a program for what it prints and how it ended, and the gate
                    that lets only so many tasks work at once
```

Beside `Hangar/`, `HangarRelay/` is a local Swift package, the session side of a tab on the relay (see "The session side"). It is in the project's tree as `{ "path": "HangarRelay" }`, with no entry in `"packages"`, and the targets link its products without naming a package: only a package in the tree has its test target in the schemes. A package that is open as a dependency cannot be opened as part of the tree, so moving from one form to the other needs Xcode quit and `UserInterfaceState.xcuserstate` deleted.

```
HangarRelay/
├── Package.swift
├── Sources/
│   ├── HangarRelay/             the library: the session side, the protocol, the process
│   ├── HangarSession            a link to `HangarSession/` beside the package, for Linux
│   └── HangarRelayTestSupport/  what the session side's tests share, and the app's tests use
├── Tests/
│   ├── HangarRelayTests/        the session side's tests
│   └── XCTMain.swift            the tests' entry point on Linux
├── build.sh, Package.resolved   the Linux build
├── Shims/                       what Swift Testing needs to build for Linux
└── Tools/window.py              plays a window by hand on a Linux machine
```

Beside `Hangar/` too, `LaunchAgents/` holds the two files that describe the daemon's launch agent to the system, one for each configuration (`com.secfolder.Hangar.daemon.plist`, `com.secfolder.Hangar.debug.daemon.plist`). They are in the project's tree as a group, and a copy phase of the `Hangar` target, "Embed Launch Agent", puts them into `Contents/Library/LaunchAgents` (`"bundle-base-path": "contents-directory"`, `"relative-path": "Library/LaunchAgents"`); `EXCLUDED_SOURCE_FILE_NAMES` for each configuration leaves out the other's, so that a build carries its own agent alone. They are not inside `Hangar/`, whose folder entry would copy them as resources.

Beside `Hangar/` too, `HangarProgram/` holds `main.swift`, the app's program, `Contents/MacOS/Hangar`, and nothing else: it calls `HangarMain.main()` and holds no code that logs, no Swift type and nothing that anyone would look for in a crash report, because its UUID is the same in every build (below), and the system's log, a debugger and a crash report find what belongs to an image by its UUID (`docs/server-research.md`, section 12.10). All of Hangar's code, `Hangar/`, is the framework target `HangarKit`, which the app's tests import (`@testable import HangarKit`). `HangarMain` is the only `public` declaration in it, for the program: everything else reaches the tests through `@testable`. The `Hangar` target, the app, has `HangarProgram/` as its folder entry, links `HangarKit` and embeds it with a copy phase, "Embed Frameworks" (`"bundle-base-path": "frameworks-directory"`, the product in it with `"code-sign-on-copy": true`), and links the packages' products, which the program does not use, only so that the app embeds their frameworks. It has `ENABLE_DEBUG_DYLIB = NO`, so that a debug build has the shape of a release build, and `ASSETCATALOG_COMPILER_GENERATE_ASSET_SYMBOLS = NO`: the symbols generated for its asset catalog would be code in the program, and `HangarKit` could not see them, so an asset is named by its name (`Image("ClaudeLogo")`), which `Bundle.main` finds.

The resources in `Hangar/` stay the app's, where `Bundle.main` finds them; the framework has none. They are the asset catalog, `Attention/Sounds/`, `Config/Fonts/`, `Config/Themes/` and `ClaudeCode/claude-logo-NOTICE.txt`, and those folders hold resources alone, never a Swift file, which nobody would compile. The `Hangar` folder entry in `project.xcproj` excludes them from `HangarKit` with `membership-exceptions`, a folder by its name, and has them in the app with `inclusions`, file by file, because an inclusion of a folder does not bring its files. So:

- a new file in one of those folders goes into the app's `inclusions`, and nowhere else;
- a new resource folder goes into `HangarKit`'s `exclusions`, and its files into the app's `inclusions`;
- what is added to the asset catalog needs nothing: the catalog is one entry in both lists.

`AppResourcesTests` reads `HangarKit`'s `exclusions` from the project and finds every file under them in the app, and no Swift file among them, so a file that was not listed fails a run.

Beside `Hangar/` too, `Scripts/` holds `pin-program-uuid.py`, which a script phase of the `Hangar` target, "Pin the Program's UUID", runs after "Embed Launch Agent", after linking and before signing: it gives the app's program, and its dSYM, the same Mach-O UUID in every build of a bundle identifier (`docs/server-research.md`, section 12.10). The phase writes the linked program, so the target has `ENABLE_USER_SCRIPT_SANDBOXING = NO`, and it has no outputs, so it runs in every build. It fails when a build that makes a dSYM (every one whose `DEBUG_INFORMATION_FORMAT` is not `dwarf`) has none, and signs the program ad hoc when the build signs nothing (`CODE_SIGNING_ALLOWED = NO`), because the new UUID breaks the linker's signature. It runs `python3`, which is Xcode's: a Mac that builds Hangar needs nothing else. A test reads the UUID from the built program, and holds that the program has no format of a log line and no Swift type or protocol, and the framework has.

Beside `Hangar/` too, `HangarSession/` holds `main.swift`, the entry point of `hangar-session`, and the program's log on each system, and nothing else: what the program does is in the library's `Process/`, where tests reach it. Xcode's `hangar-session` target has it as its folder entry and links the library. It is not inside the package, because Xcode cannot open a directory as a package while a folder entry of the project is inside it. The package reaches it through the link `Sources/HangarSession`, and has the program as a target of its own only for the Linux build, which `build.sh` asks for with `HANGAR_LINUX_BUILD`: in Xcode its product would have the name of Xcode's target and be built into the same folder.

`build.sh` builds `hangar-session` for Linux, with the same manifest. The Swift version in it and the version of Swift Testing in the manifest follow Xcode's Swift. It compares what is still said twice with Xcode's project, the Swift settings of the `hangar-session` target and SwiftTerm's revision in each `Package.resolved`, and stops when something differs. A `swift build` on the Mac, without `HANGAR_LINUX_BUILD`, resolves the package without Swift Testing and drops its pin from `Package.resolved`: that change is not kept.

The app's tests mirror the app's folders under `HangarTests/`. Helpers that several test files share are in `HangarTests/Support/`.

## The session side

The library `HangarRelay` (`HangarRelay/Sources/HangarRelay/`) holds the session side of a tab behind the relay: the shell's process and its pty, behind the protocol through which the session knows whatever runs its shell (`ShellRunning`, with `PtyShell` for a real one), the splitter that finds what may be a question, the headless terminal that answers, the inbox, the relay's actor, and `RelaySession`, which is all of them together, the choosing of a shell on the machine a session runs on, for a window that leaves it to the session (`HostShell`, with the machine and its account as values), and the log the session side is handed (`SessionLog`), which the server and the transport over descriptors write to. It also holds the paint: the painter that brings a fresh terminal to where the headless one is, the modes it asks the terminal for, the paint and its steps as values, and the fingerprint that tells whether a painted terminal ended up there. It is linked into two programs: the app, which on a Mac is also the program of a session and of the daemon that starts sessions (`Hangar session`, `Hangar daemon`), and `hangar-session`, the tool that holds the shell of a tab on a Linux machine, and that tests start. The tool is not inside Hangar.app: a session on a Mac has to be the app's own executable. The app with its window uses its values, the protocol, the transport, the socket, `SessionProgram` and `ShellPty` for a tab whose view runs its shell; the rest runs in a session's process, and in the app with its window only under tests. Being a module of its own keeps it apart from the app: the compiler refuses a type of the app there, and the app sees only what is `public`, which is what the app uses and no more. Its tests reach the rest with `@testable import`. And it keeps to these rules:

- It imports Foundation, Synchronization and SwiftTerm, and Dispatch where a source is made. No AppKit, no SwiftUI. It has no `#if` and names no system's module outside `Process/Platform/`: it builds for Linux.
- It uses no type of the app: no workspace, tab, config, store or view. What goes in and comes out are bytes and its own values (`TerminalSize`, `WindowColors` and the `WindowColor` it is made of, `RelayOutput`, `RelayPaint`, `RelayProgramStatus`, `ShellProcesses`). Nothing that goes in or comes out is a type of SwiftTerm's. The values that are written into a message are `Codable`, each with its names in a message written out (`CodingKeys`), and an enum that travels has its names in a message as raw values, so that renaming a property or a case cannot change them.
- Everything in it is `nonisolated`: the package has no default isolation, and its types say so as well. Nothing there runs on the main actor, and nothing there says anything to the person: a text for them is worded on the side with the window.
- The side with the window depends on it, never the other way round. `ShellRelaying`, the protocol through which `RelayedShell` knows the session side, is declared on the side with the window, in `Terminal/`, with its fake and the client (`SessionClient`). The extension that makes `RelaySession` conform, which only tests use, is in `HangarTests/Support/`. `DirectShell` also uses `ShellPty`, for the pty its own view holds.

`Wire/` holds the session protocol, which is what the window and the session side say to each other once they are apart (`docs/server-research.md`, section 12.4): the frames and the reader that finds them, the messages of both directions as values with how each travels, the hello and the emulator's identity, what the two sides agree on and the features they name, the bounds of the numbers a peer may send, the transport, and the server, an actor that serves one window after another, tells what happens to it, reads a window's requests and calls `RelaySession` with them, and says in a log it is handed (`SessionLog`) how a connection went. It keeps to the rules above, and to these:

- Its own files import Foundation and SwiftTerm, and neither Darwin nor `os`, because the protocol has to build for Linux too.
- A frame of a kind or on a channel that is not known, and a message of a type that is not known, is skipped and not an error, and so is a field or a name inside a message: a newer peer can say something new.
- A number a peer sends is checked where the message is read, before it is used (`WireLimits`).

`Process/` holds what makes the session side a process: the transport over two file descriptors or one socket with its send queue, what is set on a descriptor, what says when one can be read or written, the socket's address, its peer and its errors, the folder a named session's socket is in and what holds it against the system's cleaner, the listener, which program becomes a session and how it is asked (`SessionProgram`), what a session program is asked to do, starting a session cut loose from whoever asked, the line it says when it listens, what a session that is served is made of, what happens to it, how long it waits and when it is done, waiting with a limit, which process a session is and ending it by that process, taking the protocol off the standard descriptors, signals as a stream, what the machine a session's process runs on is, read from the system, what the program exits with as numbers that keep their meaning (`SessionExitStatus`), and `SessionProcess`, which serves one window after another until the session is done, passes bytes between its standard descriptors and a socket, or tells the session behind a socket to end. `Platform/` there holds what macOS and Linux do differently, each system's in files of its own, extensions of `Platform`, each `nonisolated` itself, and the two forms of `DescriptorWatch`, and is the only place that knows which system it is. The app uses the transport, the descriptor flags and the socket, for its end of a connection and to end a session by its process, the exit statuses, to tell what a command on another machine came to and what a daemon's answer means, `SessionProgram`, to say which program a session is, and, in its modes, `SessionProcess`, the starter, the listener and the signals: the daemon listens as a session does.

The session side's tests are the package's test target, `HangarRelayTests`, in `HangarRelay/Tests/HangarRelayTests/`, those of the protocol in its `Wire/`, those of the process in its `Process/`. Both shared schemes run them beside `HangarTests`, outside any app: a test that starts `hangar-session` finds it beside the app the tests run in or beside the tests' bundle, where Xcode builds its target, or where `HANGAR_SESSION_TOOL` says. The `HangarTests` target depends on the tool's target for that; the app's does not. The tests of the side with the window, the client and the launcher of `hangar-session` among them, are in `HangarTests/Terminal/`. A test of the session side plays the shell: it hands the session a shell that starts nothing and records what it is told (`FakeShell`), puts into the session's inbox what a shell would print, and says what the shell's processes are. What the session side's tests share is the library `HangarRelayTestSupport`, which `HangarTests` links too: a module of its own, it cannot name a type of the app. A test file imports both modules with `@testable import`.

## Helpers

A file that belongs to no feature goes to `Hangar/Helpers/`: an extension of a type Hangar does not own (`Array+Identifiable.swift`, `Optional+Is.swift`), or a tool that knows nothing about workspaces, tabs or terminals (`Debouncer.swift`). Helper files that belong together get a folder inside it, as `MiddleClick/` has. No Swift file stays at the root of `Hangar/`.

An extension that is about one feature stays with that feature, even when the type is a standard one: `Bool+SidebarVisibility.swift` is in `Window/`.

## Samples

Ready-made values for previews and tests live beside the model, in `Type+Samples.swift`: `Workspace.sample(tabs:selected:)` is in `Workspaces/Workspace+Samples.swift`. A preview or a test that needs a workspace takes it from there and does not build one by hand. Like the fakes, a samples file is not wrapped in `#if DEBUG`: previews are compiled in release builds too.

What only tests need is in `HangarTests/Support/`: `tabID`, `WorkspacesState.sample(ids:selection:)`, `TemporaryFolder`, `expect`, `isToldOfChange`, `ViewlessTerminal`, a SwiftTerm terminal without a view for tests that paint one terminal into another and compare the two, and for the session side and its protocol `FakeShell`, which is there and not beside `ShellRunning` so that `hangar-session` does not carry it, `WirePeer`, which plays one end of a connection by hand, `ChoppedTransport`, which cuts what is sent into small pieces, `MemoryPipeEnd`, a pipe in memory between two ends of the protocol, `SessionClient.inApp()`, a client with a session inside the test's process, which ends with its window, as `SessionServer.servingOneWindow` has a server do, `SessionSandbox`, which gives a test a folder for real sessions and ends them afterwards, whichever of the two programs they are and never the test's own process, with a launcher as the app has one, the app's own program in a mode and a daemon of the test's own, each in a file of its own, `ToolRun`, running `hangar-session` to its end, `SystemByHand`, what a test asks each system in its own way, a file for each, `DescriptorPipes`, real pipes, pairs of connected sockets and what a test does to a descriptor by hand, `SocketByHand`, what a test does to a session's socket by hand, `Collected`, which keeps what is handed over on any thread, `Wiring`, the ways a test connects the two ends, `SeenOutputs`, which reads what a session side has for the window, `LogLines`, which keeps what the session side wrote to its log, `Flag`, which one thread raises and another looks at, `LocalToolSSH`, which stands in for `ssh` by running the session program on the test's own Mac, so that the launcher of sessions on other machines is tested against real sessions, `OnThisMac`, the short ways a test says that a tab is on this Mac, where the app's code says it in full, and samples of the values that travel, each in its `Type+Samples.swift` (`WindowColors.sample`, `WireHello.sample`, `ShellStart.sample`, `TerminalSize.sample`, `RelayPaint.sample`, `HostMachine.sample`). Of these, `tabID`, `WorkspacesState.sample(ids:selection:)`, `expect`, `isToldOfChange`, `SessionClient.inApp()`, `SeenOutputs`, `LocalToolSSH`, `OnThisMac`, `DaemonStarterTesting`, what the tests of the daemon's starter share, and the sandbox's launcher, app program and daemon name a type of the app and are in `HangarTests/Support/` itself, with the extension that makes `RelaySession` a `ShellRelaying`. The rest is in the package, in the library `HangarRelayTestSupport` (`HangarRelay/Sources/HangarRelayTestSupport/`).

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

The Xcode project uses a folder-synced group, so adding, moving or deleting files on disk is enough; the project file needs no edit. A resource in `Hangar/` is the exception: it is listed for the app (see the resources above).

A file added under one of the package's targets in `HangarRelay/Sources/` or `HangarRelay/Tests/` is in that target, as SwiftPM finds it; the project file needs no edit. What the app uses of a new declaration of the library is made `public`, and nothing more. A file added to `HangarSession/` is in Xcode's `hangar-session` target, and through the link in the package's program for Linux. AppKit and SwiftUI would build in the package on macOS: the rule in "The session side" keeps them out, and the Linux build does. Xcode builds nothing for Linux, so a change under `HangarRelay/` or `HangarSession/` is built and tested for Linux before it is merged: `HangarRelay/build.sh x86_64 --tests`, then U-2 of `docs/manual-tests.md`.

The Swift settings, the deployment target, the versions, the signing style and the team are the project's, in `project.xcproj`'s own `build-settings`, and every target has them from there; a target writes out only what is its own. `HangarKit` adds the default isolation, `MainActor`, which the app's code has; `Hangar`, the app, whose program is a stub, adds none, and the tests none either. The package's Swift settings are the app's, in `Package.swift`, without its default isolation. The `hangar-session` target has the deployment target from the project, and writes the Swift settings out a second time, `HangarKit`'s default isolation with them, so that its two files mean what the package's program means on Linux: `build.sh` reads them from the tool's target and stops when they differ from what `Package.swift` repeats. A change to a Swift setting of the project or of `HangarKit` is made on the tool too, and in `Package.swift`. Its bundle identifier differs between Debug and Release as the app's does.

The texts macOS shows when a program in a tab asks for something Hangar is asked about (`NS…UsageDescription`) are `INFOPLIST_KEY_…` build settings of the `Hangar` target, each beginning "A program running in Hangar would like to", and the entitlements a release build needs for them are build settings too (`ENABLE_RESOURCE_ACCESS_…`, `AUTOMATION_APPLE_EVENTS`). A test reads them from the built app.

One file in `Hangar/` is the exception: `Hangar/Info.plist`. It holds only what the generated Info.plist cannot: the exported type of a dragged tab (`com.secfolder.Hangar.tab`, see `Tabs/UTType+HangarTab.swift`), and `ATSApplicationFontsPath`, which makes the font in `Config/Fonts/` available to the app. The `INFOPLIST_FILE` build setting points to it, and the `Hangar` folder entry in `project.xcproj` excludes it from `HangarKit`'s membership with `membership-exceptions`, and does not include it in the app's, so that it is not also copied in as a resource.
