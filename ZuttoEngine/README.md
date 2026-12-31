# ZuttoEngine

Everything Zutto's iPhone app does below its screens: it knows the machines, keeps an SSH connection to each, follows the Zutto there, asks it for changes and runs a tab's terminal. **A screen reads objects and calls functions**, and never meets SSH, a protocol, a file or the keychain. You draw the screens in `ZuttoMobile/`, which is yours; this page is all you need of the rest.

**Your first five minutes.** Open `Zutto.xcodeproj`, scheme `ZuttoMobile` (under `ZuttoMobile (Release)` Xcode draws no preview: "Cannot use previews in this file"), an iPhone Simulator with iOS 27. The first build stops at the terminal library's build plug-in: choose Product > Build, click the issue "SwiftTermBuildInfoPlugin … must be enabled", and **Trust & Enable**, once on a Mac. The canvas starts paused: click its arrow. **The first preview takes a few minutes**, as it builds everything and starts a Simulator; every later one about a quarter of a minute. For dark mode take the canvas's Color Scheme switch: its Color Scheme Variants ended the preview of a `List` when we tried them (Xcode 27.2).

**Rows missing in the canvas are Xcode's fault, not yours.** From the second section of a `List` on, the canvas of Xcode 27.2 draws only the first row of a nested `ForEach` and leaves the others blank, with plain SwiftUI and fixed texts too. The running app draws them all: to see a list as it is, run it on made-up data (`-preview`, in the last section).

## Import, and the first preview

<!-- sample: first-preview -->
```swift
import SwiftUI
import ZuttoEngine

struct HomeScreen: View {
    @Environment(ZuttoStore.self) private var store

    var body: some View {
        List {
            ForEach(store.machines) { machine in
                if case .troubled(let trouble) = machine.standing {
                    Section(machine.name) { Text(trouble.explanation) }
                }

                ForEach(machine.workspaces ?? []) { workspace in
                    Section("\(machine.name): \(workspace.label)") {
                        ForEach(workspace.tabs) { TabLine(tab: $0) }
                    }
                }
            }
        }
    }
}

/// Reads the tab's object: a changed dot draws this row again, and no other.
struct TabLine: View {
    let tab: WorkspaceTab

    var body: some View {
        Label(tab.label, systemImage: tab.signal == .needsYou ? "exclamationmark.circle" : "terminal")
    }
}

#Preview {
    HomeScreen().environment(ZuttoStore.preview())
}

#Preview("A machine that refuses the login") {
    HomeScreen().environment(ZuttoStore.preview(.loginRefused))
}
```

`workspaces` is every workspace in one flat list; `machine.items` has the person's folders too.

`ZuttoStore.preview()` is **the real engine over played machines**: nothing is read, kept or connected, and everything works in it (a new tab, a move, closing, a machine added and its host key trusted). The scenes: `.everyday` (the default), `.firstLaunch`, `.connecting`, `.hostKeyUnknown`, `.hostKeyChanged`, `.loginRefused`, `.notReached`, `.olderZutto`, `.troubles`, `.crowded`, `.longNames`, `.needsYou`, `.failedChange`, `.refusing`, `.unreadableList`, `.notSaved`, `.keyUnusable`, `.quiet`, `.noWorkspaces`, `.messageInEndedTab`, `.notifications`, `.notificationsDenied`, `.notificationTapped`. Or put one together, and have its `director` make things happen as another Zutto, a program or the network would:

<!-- sample: own-data -->
```swift
#Preview("Machines of your own, and something happens") {
    let store = ZuttoStore.preview([
        PreviewMachine("Workshop", items: [
            .workspace("Storefront", icon: "cart", color: .blue, tabs: [
                PreviewTab("claude", signal: .working, runsClaudeCode: true),
                PreviewTab("zsh"),
            ]),
        ]),
        PreviewMachine("Attic", standing: .troubled(Trouble(.noAnswer)), items: nil),
    ])

    HomeScreen()
        .environment(store)
        .safeAreaInset(edge: .bottom) {
            Button("A tab needs me") {
                if let tab = store.machines.first?.workspaces?.first?.tabs.last {
                    store.director?.set(.needsYou, of: tab.id)
                }
            }
        }
}
```

## Five things a screen must know

1. **What is observed.** `Machine`, `WorkspaceFolder`, `Workspace`, `WorkspaceTab` and `TabTerminal` are `@Observable` objects, one for one id for the whole run. Hand a row its object, as `TabLine` above: it is drawn again for what it reads and for nothing else. The lists (`machines`, `items`, `tabs`) change only when something comes, goes or moves. A path holds ids, never objects (`Machine.ID`, `Workspace.ID`, `WorkspaceTab.ID` are `Hashable` and `Codable`); `store.tab(id)` is `nil` for what is gone, or not known yet after a launch.
2. **What to call at the tap, and not in `body`.** Everything that changes something: `newTab`, `newWorkspace`, `rename`, `move`, `close`, `startAgain`, `add`, `change`, `remove`, `trust`, `tryAgain`, and a terminal's `send`, `press`, `type`, `showHere`. None waits or throws: the change is in the list when the function returns, and if the machine refuses it, the list goes back and `failedChanges` says so. Only a new machine is not in the list yet: `add` tries it, as `store.newMachine`, and it is saved once it is connected, or by `save(_:)`; `remove(_:)` leaves nothing of it. Show what failed once, at the root, as `FailureAlert` below; the system closes a sheet that is up for such an alert, with what was typed in it: hold the alert until the sheet is gone, as the app's own does (`FailureHold`), or show a bar, as `FailedChangesBar`. At the tap too: `store.closingQuestion(for:)`, as in `CloseButton`. Fine in `body`: `store.problems(in:)`, and `store.terminal(for:)` in the tab's own screen, never in a row.
3. **What `takesChanges` says.** Whether a machine, a workspace or a tab can be changed now: false while its machine is not connected, and for a second or two after every return to the app. Disable by it; a function called all the same fails as `.notConnected`.

<!-- sample: change -->
```swift
import SwiftUI
import ZuttoEngine

struct NewTabButton: View {
    @Environment(ZuttoStore.self) private var store
    let workspace: Workspace
    let open: (WorkspaceTab.ID) -> Void

    var body: some View {
        Button("New Tab", systemImage: "plus") {
            if let tab = store.newTab(in: workspace.id) {
                open(tab)
            }
        }
        .disabled(!workspace.takesChanges)
    }
}

/// Once, on the app's first screen: it says what failed, whichever button asked for it.
struct FailureAlert: ViewModifier {
    @Environment(ZuttoStore.self) private var store

    func body(content: Content) -> some View {
        @Bindable var store = store

        content.alert("Not Done", item: $store.failedChanges) { _ in } message: { Text($0.explanation) }
    }
}
```

4. **What a drag needs.** A `List` that changes under a drag, as when another Zutto moves a tab meanwhile, loses the drag, and on iOS 27.3 it can end the app. So put `.holdingLists(of: store)` beside every `reorderContainer`: copy `View+HoldingLists.swift` from the test app, which tells the engine at every update of a drag to hold what comes, goes and moves. Names, signals and a clock in a row (`Text(…, style: .relative)`) go on changing, which harms no drag. **Give each workspace a section with nothing in it but its tabs**, as `WorkspaceSection` does: with another row among them a drop lands in a wrong place. One gap is left: a tab that another Zutto opens above a lifted one, before the finger moves, can send a drop at the end to the top, and the person moves it again.
5. **What is in doubt.** What covers a terminal is one value, `cover`; under any cover, and for up to 3 s while a connection proves itself, `takesInput` is false and what is typed is refused, counted in `refusedInputs` and never sent later. On the way from one tab to another, while the old one is still in sight, refuse its keys with `terminal.refuseKeys(true)`. Disable a button by `takesInput`, never a text field, which would lose the keyboard in the middle of a sentence. What was sent just before a connection went may not have arrived: `messageInDoubt` then has the message, up to seven seconds after the screen was closed, for you to put back, and `doubtfulInput` says so of keys.
6. **A message with files.** `store.messages` has what is written in each tab: `write(_:with:in:)` puts a text and `MessageAttachment`s, files on the phone, into a tab's field, `inField(of:)` shows it, and `terminal.sendMessage()` sends it. One with files stays there, `.sending`, until it was pasted; one that is not sent is `.written` again. That goes on by itself, whatever is on screen: **a screen shows what these say and never moves them on.** `terminal.sending` says where it is: `.uploading`, with `progress` for a ring, `.pasting`, then `.sent` or `.failed`, whose `explanation` is a sentence; set it `nil` once that was read. `stopSending()` stops it while the files are on their way. The tab has to stay open until then. One that may not have arrived is in its field again by itself, with its files, as soon as nothing else is there: `mayHaveArrived` says so. A file is written with `store.messages.files.keep(_:id:name:)`, and goes with its message. What was not sent is there again in the next run (`keepsUnfinished`), and so is the form of a new machine that a screen puts into `newMachineForm`.

<!-- sample: terminal -->
```swift
import SwiftUI
import ZuttoEngine
import ZuttoTerminal

struct TabScreen: View {
    @Environment(ZuttoStore.self) private var store
    let id: WorkspaceTab.ID

    var body: some View {
        TerminalScreen(terminal: store.terminal(for: id))
    }
}

struct TerminalScreen: View {
    let terminal: TabTerminal
    @State private var message = ""

    var body: some View {
        TerminalSurface(terminal)
            .opacity(terminal.cover == nil ? 1 : 0.4)
            .safeAreaInset(edge: .bottom) {
                HStack {
                    TextField("Message", text: $message).onSubmit(send)
                    Button("Send", action: send).disabled(!terminal.takesInput)
                }
            }
            .onChange(of: terminal.messageInDoubt, initial: true) { _, doubt in
                // Never over what the person has written since.
                if let doubt, message.isEmpty {
                    message = doubt.text
                    terminal.messageInDoubt = nil
                }
            }
    }

    /// What is refused stays in the field.
    private func send() {
        if terminal.send(message) { message = "" }
    }
}

#Preview("Shown in another Zutto") {
    TerminalScreen(terminal: .preview(cover: .shownElsewhere))
}

#Preview("A tab of a store, by its id") {
    let store = ZuttoStore.preview()
    TabScreen(id: store.tabsWithNews[0].id).environment(store)
}
```

`import ZuttoTerminal` only where the terminal is shown, and in the entry file. In sight a `TerminalSurface` attaches its tab; popped, it lets go. `TabTerminal.preview(_:cover:hasPicture:…)` is a made-up terminal that echoes what is typed, for a screen that takes the terminal and not the id.

## Notifications

`store.notifications` is one value with everything the screen shows: whether they are on, the first `problem` that keeps them from coming, and each machine with its `state` and the `test` that was asked for. `turnNotifications(on:)` asks the person for permission, tells the push server and each machine's Zutto, and puts the number of tabs that need the person on the icon; `notify(ofFailed:ofFinished:)` adds the other two kinds. `setNotificationRules(_:)` changes when they come and `loadNotificationLog(from:)` reads why one did or did not, for a page of a Debug build.

<!-- sample: notifications -->
```swift
import SwiftUI
import ZuttoEngine

struct NotificationsPage: View {
    @Environment(ZuttoStore.self) private var store

    var body: some View {
        List {
            Toggle("When a Tab Needs You", isOn: Binding { store.notifications.isOn } set: { store.turnNotifications(on: $0) })
                .disabled(!store.notifications.canChange)

            ForEach(store.notifications.machines) { machine in
                LabeledContent(machine.name) {
                    Button("Test") { store.testNotifications(from: machine.id) }
                        .disabled(!machine.canTest)
                }
            }
        }
    }
}

#Preview("Notifications") {
    NotificationsPage().environment(ZuttoStore.preview(.notifications))
}
```

What the system tells an app's delegate alone goes into the store: `took(notificationToken:)`, `arrived(notification:)`, which answers what to show while the app is in front, and `tapped(notification:from:)`. What a tap leads to is then in `notificationTarget`, until `showedNotificationTarget()`; copy `AppDelegate`, `ShownStore` and `RootScreen` from `ZuttoMobile/`. Say `isUnderASheet(_:)` whenever one of your sheets comes or goes: a message about the open tab is shown only while the person cannot see the tab, and each machine is told which tab is on the screen, so that no phone is told what the person sees. For the same reason a screen that lays something of its own over a terminal, or hides it, hands the surface `isHidden: true` meanwhile.

## Where the model code is

`ZuttoEngineDemo/` is our very plain test app. Take from it how a thing is written, not how it looks: `MachineList` (the list, pull to refresh), `WorkspaceSection`, `WorkspaceHeader`, `FolderRow`, `TabLink` (rows that read objects), `MachineForm` (a draft and its problems), `HostKeyQuestionSection`, `TroubleSection` (a trouble's sentence and its button), `TerminalPage` with `CoverNotice`, `KeyButtons`, `MessageField`, `MachinePage` with `ReorderPosition+Item` (reordering), `CloseButton` (the closing question), `FailedChangesBar`. `ScenesPage` shows every scene and made-up terminal; its "Happen" menu is the director.

## From the preview to the app

1. **Your screen in the app.** In `ZuttoMobile/App/ZuttoMobileApp.swift` put it in place of `FirstScreen()`, whose file goes then, with `.modifier(FailureAlert())` before the `.environment(…)`.
2. **Run it on made-up data.** Product > Scheme > Edit Scheme… > Run > Arguments, and tick `-preview`. The app then takes `ZuttoStore.preview()`.
3. **Real machines.** Without the tick the store is `ZuttoStore.live`, which begins with no machine, so the app needs a form of yours first; `MachineForm` is the model. Then put the phone's key line (`store.phoneKey`) into `~/.ssh/authorized_keys` on the machine, add it, and trust its host key.

**A Debug build reaches only the Zuttos of Debug builds** on a machine, so that trying a build never touches your sessions (`store.build.reachesDebugAgents`); the scheme `ZuttoMobile (Release)` is for your own iPhone and your everyday Zutto. It has no preview's data: a store that `preview()` makes there is empty and connects to nothing, so `.preview(` in the entry file stays inside its `#if DEBUG`; `store.isMadeUp` says which a store is. What it has is the app's demo, `ZuttoStore.demo()`: two played machines whose tabs answer, for whoever has no machine at hand, with `store.isDemo` for what a screen says only there. `ZuttoMobile/check.sh` checks the app's borders, and the engine whole.
