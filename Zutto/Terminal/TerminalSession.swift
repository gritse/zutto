//
//  TerminalSession.swift
//  Zutto
//

import AppKit
import SwiftTerm
import ZuttoRelay

/// One tab's terminal and its login shell, with everything that is kept about them while
/// the tab is open. Ending the session ends all of it.
///
/// The shell runs in one of two ways, which is decided when the tab opens: the terminal
/// view runs it itself, or a session holds it, which the window speaks the session
/// protocol to, and its output passes a headless terminal on the way to the view. Which
/// it is, is not read from the settings here: a tab on the relay is handed its session
/// side. What differs between the two is behind `TabShell`. A session outlives the app,
/// so a tab on the relay can also be one that finds its shell running.
///
/// What the shell and the terminal tell is in `TerminalSession+Reports.swift`, what is
/// asked of the running shell in `TerminalSession+Shell.swift`, and what is done to the
/// terminal view in `TerminalSession+View.swift`.
final class TerminalSession {
    /// The tab the session belongs to, which it reports with. It changes when the tab
    /// moves to another workspace.
    private(set) var tab: WorkspaceTab.ID

    /// What runs the tab's shell, which is one of two things for as long as the tab
    /// is open.
    private enum Backing {
        /// The tab's terminal view runs the shell itself. The tab has that view for
        /// as long as it is open.
        case direct(DirectShell, ZuttoTerminalView)

        /// A session holds the shell behind the relay. The shell here holds the
        /// tab's terminal view, which it can be without.
        case relayed(RelayedShell)
    }

    private let backing: Backing

    /// The settings the terminal view is styled with, kept for the view that comes
    /// next when a tab behind the relay gets a fresh one.
    private(set) var config: Config

    /// Receives what the terminal reports: a new title, a shell that exited.
    var onEvent: (WorkspaceTab.ID, TerminalEvent) -> Void = { _, _ in }

    /// Which tab the window has focused now, asked when the tab's view lands in it.
    var focusedTab: () -> WorkspaceTab.ID? = { nil }

    /// Receives the images a paste in the tab would send to its machine. Set for a tab
    /// on another machine alone: with none, or with `remote-image-paste = false`, a
    /// paste in the tab pastes as on this Mac.
    var onImagesPasted: ((WorkspaceTab.ID, ImagePasteTrigger, ImagePasteKey) -> Void)? {
        didSet {
            if let terminal {
                takeImages(of: terminal)
            }
        }
    }

    /// Receives what a program in the tab asks of the clipboard. Without it, what is
    /// asked is dropped: nothing is read or written.
    var onClipboardAsked: ((WorkspaceTab.ID, ClipboardAsk) -> Void)? {
        didSet {
            if let terminal {
                takeClipboard(of: terminal)
            }
        }
    }

    /// The folder the scripts of the shell integration are written under for a shell
    /// the tab's own view runs (the old view), or `nil`, with which such a shell is
    /// started as it is. A session's shell has them from its holder, not from here.
    var shellScriptsFolder: String?

    /// When the shell was started, to tell how long it ran when it ends.
    private(set) var shellStartedAt: ContinuousClock.Instant?

    /// Whether a key was pressed in the terminal since it was created. A command the
    /// app means to enter for the person is not entered on top of what they typed.
    private(set) var keyWasPressed = false

    /// The wait for the shell's first prompt, which a command for the shell is entered at.
    let firstPrompt = FirstPromptWait()

    /// What follows 300 milliseconds after Return was pressed: long enough for a `cd`
    /// to have run. The command is reported with where the shell is then, and a program
    /// that is gone is forgotten. One report waits, so holding Return down makes one.
    let afterReturn = Debouncer<WorkspaceTab.ID>(delay: .milliseconds(300))

    /// The wait a title is passed on after, so that a command that is over at once
    /// does not make the tab's name blink.
    let titleSettle: TitleSettle

    private var hasEnded = false

    /// Creating a session starts no shell: `start(in:)` does.
    ///
    /// - Parameter session: The session side of a tab on the relay. Without one, the
    ///   tab's terminal view runs the shell itself.
    /// - Parameter settle: How long a title has to hold before it is passed on. A test
    ///   hands in a short one.
    convenience init(
        tab: WorkspaceTab.ID,
        config: Config,
        session: (any ShellRelaying)? = nil,
        settle: TitleSettle.Times = .usual
    ) {
        guard let session else {
            let terminal = ZuttoTerminalView(frame: .zero)

            self.init(tab: tab, config: config, backing: .direct(DirectShell(terminal: terminal), terminal), settle: settle)

            return
        }

        let shell = RelayedShell(terminal: RelayedTerminalView(frame: .zero), session: session)

        self.init(tab: tab, config: config, backing: .relayed(shell), settle: settle)
    }

    /// The session of a tab that finds the session it ran in again, after a launch.
    /// Its shell runs there already, so `start(in:)` is not called for it: nothing
    /// is known of when that shell started, and no first prompt is waited for. It has
    /// no view until its session has painted one, which `reattach()` asks for.
    ///
    /// - Parameter session: The session side of the session the tab ran in.
    convenience init(
        tab: WorkspaceTab.ID,
        config: Config,
        rejoining session: any ShellRelaying,
        settle: TitleSettle.Times = .usual
    ) {
        self.init(tab: tab, config: config, backing: .relayed(RelayedShell(terminal: nil, session: session)), settle: settle)
    }

    private init(tab: WorkspaceTab.ID, config: Config, backing: Backing, settle: TitleSettle.Times) {
        self.tab = tab
        self.config = config
        self.backing = backing
        titleSettle = TitleSettle(settle)

        relayed?.comparesRepaints = config.comparesRepaints

        if let terminal {
            prepare(terminal)
        }

        listenToShell()
    }

    /// The tab's shell, and the way its output reaches the terminal.
    var shell: any TabShell {
        switch backing {
        case .direct(let shell, _): shell
        case .relayed(let shell): shell
        }
    }

    /// The shell again, when it runs behind the relay. `nil` for a tab whose view
    /// runs the shell.
    var relayed: RelayedShell? {
        guard case .relayed(let shell) = backing else {
            return nil
        }

        return shell
    }

    /// The view that shows the terminal. It stays alive here while its tab is off
    /// screen. `nil` while a tab behind the relay has none.
    var terminal: (any TabTerminal)? {
        switch backing {
        case .direct(_, let terminal): terminal
        case .relayed(let shell): shell.terminal
        }
    }

    /// Takes other settings: the view is styled with them, and so is a view that
    /// comes later. A view off screen takes the appearance's colors too, and a tab
    /// behind the relay without a view tells its session the colors in effect, when
    /// they are handed in.
    func apply(_ config: Config, colorsInEffect colors: WindowColors? = nil) {
        self.config = config
        terminal?.config = config
        relayed?.terminal?.followAppearance()

        if let colors {
            relayed?.takeColorsInEffect(colors)
        }

        relayed?.comparesRepaints = config.comparesRepaints

        if let terminal {
            takeImages(of: terminal)
        }
    }

    /// A key that types something was pressed in the terminal.
    func noteKeyPressed() {
        keyWasPressed = true
    }

    /// Starts the login shell.
    ///
    /// - Parameter directory: Where the shell starts. `nil`, or a directory that is
    ///   gone, means the home directory.
    func start(in directory: String?) {
        let home = FileManager.default.homeDirectoryForCurrentUser.path

        guard let directory else {
            startShell(in: home)
            return
        }

        // Whether a saved directory is still there can take a while to find out, on a
        // volume that does not answer. The terminal is on screen meanwhile, without a shell.
        Task {
            let directory = await StartDirectory.resolve(directory, fallback: home)

            // The tab may have closed while the check ran.
            guard !hasEnded else {
                return
            }

            startShell(in: directory)
        }
    }

    private func startShell(in directory: String) {
        let account = UserAccount.current
        let shell = account.shell

        let environment = ShellEnvironment.make(
            from: ProcessInfo.processInfo.environment,
            shell: shell,
            version: Bundle.main.marketingVersion,
            account: account,
            tools: ToolLink.linkedFolder(),
            scripts: scriptsFolder(for: shell)
        )

        shellStartedAt = .now

        // A leading dash in argv[0] makes the shell run as a login shell.
        self.shell.start(
            executable: shell,
            environment: environment,
            name: "-" + (shell as NSString).lastPathComponent,
            directory: directory
        )
    }

    /// The scripts of the shell integration, written for the shell the tab's own view
    /// is about to run, when the settings ask for them and the shell has one: `nil`
    /// otherwise, also when they could not be written, and for a shell that a session
    /// runs, whose holder has its own.
    private func scriptsFolder(for shell: String) -> String? {
        guard relayed == nil, config.integratesShells, let shellScriptsFolder else {
            return nil
        }

        return ShellIntegration.scripts(forShellAt: shell, under: shellScriptsFolder)
    }

    /// Ends the shell and releases the terminal. Nothing is reported from then on, and
    /// nothing that was waiting to happen in the session happens.
    func end() {
        hasEnded = true

        // The tab is already gone from the state, so its terminal must not report back.
        shell.stopReporting()
        firstPrompt.cancel()
        afterReturn.cancel(tab)
        titleSettle.cancel()

        shell.terminate()

        if let terminal {
            letGo(of: terminal)
        }
    }

    /// Lets go of the session without ending its shell, and releases the terminal.
    /// Nothing is reported from then on. The shell runs on where it is: this is for
    /// a tab whose connection is given up, to be made again later.
    ///
    /// A tab whose view runs its shell has nothing to let go of but the shell, and
    /// is ended.
    func letGo() {
        guard let relayed else {
            end()

            return
        }

        hasEnded = true

        relayed.stopReporting()
        firstPrompt.cancel()
        afterReturn.cancel(tab)
        titleSettle.cancel()

        relayed.letGo()

        if let terminal {
            letGo(of: terminal)
        }
    }

    /// Hands the session to the tab's new id, after the tab moved to another workspace.
    /// What it reports from now on carries the new id, and a report of a command that
    /// was entered just before, which waits under the old one, waits under the new one.
    /// A title that waits to be passed on is passed on with the id the tab has then.
    func move(to newTab: WorkspaceTab.ID) {
        let reportWasDue = afterReturn.isScheduled(tab)

        afterReturn.cancel(tab)
        tab = newTab

        if reportWasDue {
            reportCommandSoon()
        }
    }
}
