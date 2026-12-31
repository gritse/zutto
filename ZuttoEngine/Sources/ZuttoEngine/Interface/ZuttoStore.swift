//
//  ZuttoStore.swift
//  ZuttoEngine
//

internal import Foundation
public import Observation
internal import ZuttoClient

/// Everything a screen reads and asks. One for the whole app, handed down with
/// `.environment(store)`.
///
/// Inside it is built as the Mac app's store: one state of values, which only the
/// reducer changes, and effects that handlers carry out through services. A screen
/// never reads the state: once the actions of a `send` were taken, the store's objects
/// are written from it, each property only when its value changed.
@MainActor @Observable
public final class ZuttoStore {
    /// Whether the list of machines is kept on this phone.
    public internal(set) var storage = Storage.ready

    /// The machines, in the order they were added. It changes when one comes or goes, and for nothing else.
    public internal(set) var machines: [Machine] = []

    /// The machine that `add` is trying and that is not saved: it is not in `machines`, and is gone with the run. `nil`
    /// once it was connected, which saves it, or was saved or removed.
    public internal(set) var newMachine: Machine?

    /// The tabs that need the person, failed or finished. The most urgent first, equal ones in the list's order: for
    /// an inbox, a badge or a "next" button.
    ///
    /// They are those of the machines whose list is known and that are connected or being connected to: a machine
    /// stays in it while the app is left and comes back and while its Zutto is updated, and drops out while it is
    /// in trouble, with what it showed last. A machine that is listed under two names (`Machine.sameAs`) is in it
    /// once, with the objects of the first of its names that counts: of the second while the first is in trouble.
    ///
    /// A tab that finished or failed stays here until its program reports something else, or until its terminal
    /// was shown with nothing over it: that marks the outcome as seen, and the tab goes from here. An outcome that
    /// comes again is news again, by the moment its machine says it began. What the engine cannot know: with a
    /// machine that says no such moments, a program that worked on and finished anew while the app was away says
    /// what it said before, and stays seen; and seen is kept in memory alone, so after a launch all of it is news.
    public internal(set) var tabsWithNews: [WorkspaceTab] = []

    /// How many tabs there are and how many show which signal, over the same machines as `tabsWithNews`, and as
    /// there each machine once, whatever number of names it is listed under.
    public internal(set) var counts = TabCounts(tabs: 0)

    /// This phone's key, whose line goes into `authorized_keys` on a machine.
    public internal(set) var phoneKey = PhoneKey.making

    /// Being told what happens on the machines while the app is closed: for the screen about it.
    public internal(set) var notifications = Notifications()

    /// What the notification that was tapped leads to, until `showedNotificationTarget()`; `nil` when none was.
    public internal(set) var notificationTarget: NotificationTarget?

    /// Counted up whenever a workspace or a tab comes or goes: whoever looks an id up reads it, and is told then.
    var listChanges = 0

    /// What `failedChanges` says.
    var failed: FailedChanges?

    /// The messages that are written in the tabs, and those that were sent and are not known to have arrived.
    public let messages: Messages

    /// What was typed into the form of a new machine that was not added yet: whoever shows the form sets it with each
    /// change, and `nil` once the machine was saved or is not wanted. It is there again in the next run
    /// (`keepsUnfinished`).
    public var newMachineForm: MachineDraft? {
        didSet {
            unfinished.changed()
        }
    }

    /// How large the text of every terminal is, in whole points, within `terminalTextSizes`. It is there again in the
    /// next run.
    public var terminalTextSize: Int {
        get { look.textSize }
        set { look.set(textSize: newValue) }
    }

    /// The sizes a terminal's text can have.
    public nonisolated static let terminalTextSizes = LookFile.textSizes

    /// The size it has until the person changes it.
    public nonisolated static let standardTerminalTextSize = LookFile.standardTextSize

    /// Whether what the person did not finish, a message or a machine's form, is there again in the next run: not in
    /// a made-up store.
    public let keepsUnfinished: Bool

    /// What this app is: version, build, commit, and whether it reaches the person's Zuttos on the machines or those
    /// of Debug builds.
    public let build: AppBuild

    /// Whether this is a made-up store, one that `preview()` or `demo()` made, in a Debug build and in a Release build
    /// alike: nothing in it is kept, and it connects to no machine. An app's own store is `ZuttoStore.live`.
    public let isMadeUp: Bool

    /// Whether this is the app's demo (`demo()`), whose screens say that nothing in it is real: so of no preview, which
    /// shows what the real store would.
    public let isDemo: Bool

    /// What the engine knows, for whoever is not a screen: a test.
    @ObservationIgnored private(set) var state = MobileState()

    /// The actions that were sent while another one was being taken, in the order they came.
    @ObservationIgnored private var waiting: [MobileAction] = []

    /// Whether an action is being taken right now.
    @ObservationIgnored private var isTaking = false

    /// Called when the actions of a `send` were taken and the objects are written.
    /// For a test, which asks then whether the state and what carries it out agree
    /// (`disagreements`).
    @ObservationIgnored var afterSend: () -> Void = {}

    /// Called with each action before it is taken. For a made-up store, whose played
    /// machines answer what the person asks for themselves.
    @ObservationIgnored var beforeTaking: (MobileAction) -> Void = { _ in }

    /// What makes things happen in a made-up store of a Debug build; `nil` in every other.
    @ObservationIgnored var madeUp: PreviewDirector?

    /// The machines a made-up store is played for, which nobody else holds; `nil` for the real one.
    @ObservationIgnored var played: PlayedWorld?

    @ObservationIgnored private let kept: KeptHandler

    /// What carries out what telling this phone of its machines asks for.
    @ObservationIgnored let push: PushHandler

    /// What keeps how the terminals look. It tells an observer itself.
    @ObservationIgnored private let look: LookKeeper

    /// What keeps the machines' lists between two runs.
    @ObservationIgnored private let lists: ListKeeper

    /// What keeps messages that were not sent, and the form of a new machine.
    @ObservationIgnored private let unfinished: UnfinishedKeeper
    @ObservationIgnored let showing = Showing()

    /// The owner of the machines' connections.
    @ObservationIgnored let connections: PhoneConnections

    /// What follows the machines' agents, each on its machine's connection.
    @ObservationIgnored let agents: PhoneAgents

    /// What carries out what the open tab asks for.
    @ObservationIgnored let tabs: TabHandler

    /// What sends the messages that have files.
    @ObservationIgnored let sender: MessageSender

    /// Whoever waits in `refresh()`.
    @ObservationIgnored private let refreshing = Refreshing()

    /// What the engine's waits go by, and the time now.
    @ObservationIgnored let timing: any RetryTiming

    @ObservationIgnored private let background: any BackgroundTiming
    @ObservationIgnored private let network: any NetworkWatching

    /// Where a connection asks what is kept now.
    @ObservationIgnored private let whatIsKept: WhatIsKept
    @ObservationIgnored private let makeID: () -> UUID

    /// Reads the files before it returns, so that the first screen shows the machines
    /// with the lists they had and none has to show that it loads. The keychain is asked behind that,
    /// and nothing is asked of a machine until the app is in front (`becameActive`).
    init(services: EngineServices) {
        let kept = KeptHandler(
            files: services.files,
            keychain: services.keychain,
            keys: services.keys,
            makeID: services.makeID,
            today: services.today,
            timeZone: services.timeZone,
            deviceName: services.deviceName,
            signer: services.signer
        )

        let whatIsKept = WhatIsKept()

        self.kept = kept
        lists = ListKeeper(files: services.files)
        look = LookKeeper(files: services.files)
        self.whatIsKept = whatIsKept
        timing = services.timing
        background = services.background
        network = services.network

        connections = PhoneConnections(services: PhoneConnection.Services(
            ssh: services.ssh,
            limits: services.limits,
            times: services.times,
            timing: services.timing,
            key: {
                if let signer = kept.signer {
                    return .ready(signer)
                }

                return whatIsKept.isPhoneKeyUnusable() ? .unusable : .awaited
            },
            hostKey: { whatIsKept.hostKey($0) }
        ))

        agents = PhoneAgents(connections: connections, build: services.agents, timing: services.timing, times: services.agentTimes)

        tabs = TabHandler(
            clients: services.tabClients ?? PhoneTabClients(connections: connections, build: services.agents, hello: services.tabTimes.hello),
            timing: services.timing,
            times: services.tabTimes,
            proof: services.times.proof
        )

        push = PushHandler(
            files: services.files,
            keychain: services.keychain,
            server: services.pushServer,
            notifications: services.notifications,
            tokens: services.pushTokens,
            timing: services.timing,
            now: services.today
        )

        sender = MessageSender(connections: connections, tabs: tabs, timing: services.timing)

        messages = Messages(makeID: services.makeID, files: services.unfinished.messageFiles)
        unfinished = UnfinishedKeeper(files: services.unfinished, timing: services.timing)
        keepsUnfinished = services.unfinished.outlivesTheRun
        build = services.build
        isMadeUp = services.isMadeUp
        isDemo = services.isDemo
        makeID = services.makeID

        kept.onAction = { [weak self] action in
            self?.send(.machines(action))
        }

        // The messages are for its machines, which nobody lists any more.
        kept.onMachinesSetAside = { [messages, unfinished] in
            unfinished.setAside()
            messages.letGo()
            unfinished.changed()
        }

        push.onAction = { [weak self] action in
            self?.send(.push(action))
        }

        state.push.app = services.pushApp
        state.push.messages = services.pushMessages
        state.push.phoneName = services.deviceName
        state.push.client.isSilent = services.isMadeUp || !services.tellsOfItself

        lists.onAction = { [weak self] action in
            self?.send(action)
        }

        connections.onAction = { [weak self] action in
            self?.send(.connections(action))
        }

        agents.onAction = { [weak self] action in
            self?.send(action)
        }

        tabs.onAction = { [weak self] action in
            self?.send(.tab(action))
        }

        tabs.terminal = { [weak self] id in
            self?.showing.terminals[id]
        }

        tabs.onDoubted = { [messages] in
            messages.doubted($0)
        }

        tabs.onSettled = { [messages] in
            messages.settled($0)
        }

        sender.onBegin = { [messages] message in
            messages.begin(message.id, in: message.tab)
        }

        sender.onChange = { [messages] message, sending in
            messages.follow(message.id, of: message.tab, sending)
        }

        sender.runsClaudeCode = { [weak self] id in
            self?.reachesAssistant(in: id) == true
        }

        whatIsKept.hostKey = { [weak self] place in
            self?.state.machines.hostKey(at: place)
        }

        whatIsKept.isPhoneKeyUnusable = { [weak self] in
            self?.state.machines.phoneKey == .unusable
        }

        network.onChange = { [weak self] in
            guard let self else {
                return
            }

            send(.networkChanged(at: timing.now))
        }

        network.onOffline = { [weak self] isOffline in
            self?.send(.push(.offline(isOffline)))
        }

        messages.catalog = { [weak self] in
            self?.state.catalogListing($0)
        }

        unfinished.contents = { [weak self] in
            guard let self else {
                return nil
            }

            return UnfinishedFile(messages: messages.unfinished, catalogs: messages.catalogs, newMachine: newMachineForm)
        }

        unfinished.onRead = { [weak self] file, isBehind in
            self?.take(file, isBehind: isBehind)
        }

        messages.onChange = { [unfinished] in
            unfinished.changed()
        }

        send(.launched)
        unfinished.read()
    }

    /// Whether what is written for a tab is a message, to an assistant that takes a picture by its path, and not a
    /// command for a shell: where Claude Code runs, and in the demo where its assistant does. Whose logo a tab has is
    /// `WorkspaceTab.runsClaudeCode` alone.
    public func takesMessages(in tab: WorkspaceTab.ID) -> Bool {
        self.tab(tab)?.runsClaudeCode == true || played?.isAssistant(in: tab) == true
    }

    /// Whether what is typed into a tab reaches that assistant now: one that was killed leaves its status behind.
    func reachesAssistant(in tab: WorkspaceTab.ID) -> Bool {
        takesMessages(in: tab) && !state.isClaudeCodeGone(from: tab)
    }

    /// Goes on with what the last run left. What is there already was written since, and stays.
    private func take(_ file: UnfinishedFile, isBehind: Bool) {
        messages.load(file.messages(with: messages.files, isBehind: isBehind), from: file.catalogs)

        if newMachineForm == nil {
            newMachineForm = file.draft
        }
    }

    /// A store that goes leaves nothing running: its connections are ended, and what
    /// waits for the keychain is let go.
    isolated deinit {
        kept.stop()
        push.stop()
        unfinished.stop()
        sender.stop()
        tabs.stop()
        agents.stop()
        connections.stop()
        background.end()
    }

    /// The app is in front. The first time, and each time after it was left, the
    /// machines' connections are asked for; each time, what the phone did not hand
    /// out before, as while it was locked, is read again. The terminal's target says
    /// so for the app's one store; an app never does.
    package func becameActive() {
        send(.becameActive(at: timing.now))
        look.read()
        unfinished.read()
        unfinished.changed()
    }

    /// The app is no more in front, though it may be in sight: the machines hear it, and what the person did not
    /// finish is written while the phone is not locked yet. The terminal's target says so for the app's one store.
    package func resignedActive() {
        send(.resignedActive)
        unfinished.write()
    }

    /// The app went to the background: it is left. Every connection is let go, each
    /// once what was sent on it has left, and none is made until the app is in front
    /// again. The terminal's target says so for the app's one store.
    package func enteredBackground() {
        send(.enteredBackground)
        unfinished.write()
    }

    /// The object of an id, as a navigation path holds it; `nil` when it is gone.
    public func machine(_ id: Machine.ID) -> Machine? {
        machines.first { $0.id == id } ?? (newMachine?.id == id ? newMachine : nil)
    }

    /// The workspace of an id, as a navigation path holds it; `nil` when it is gone, or not known yet after a launch.
    /// Whoever asks in `body` may be told whenever any workspace or tab comes or goes.
    public func workspace(_ id: Workspace.ID) -> Workspace? {
        _ = listChanges

        return showing.listedWorkspaces[id]
    }

    /// The tab of an id, as a navigation path holds it; `nil` when it is gone, or not known yet after a launch.
    /// Whoever asks in `body` may be told whenever any workspace or tab comes or goes.
    public func tab(_ id: WorkspaceTab.ID) -> WorkspaceTab? {
        _ = listChanges

        return showing.listedTabs[id]
    }

    /// Tries one machine again now, also one that waits for the person, as after its key was added there. While this
    /// phone's key is not handed out yet, it asks for the key again first. A machine that is connected is asked whether
    /// it still is, and one that is being connected to is left to it.
    public func tryAgain(_ id: Machine.ID) {
        send(.connections(.tryAgain(id)))
    }

    /// Tries every machine again, as `tryAgain` does one: for `.refreshable`. It returns when each has answered or
    /// failed, a connected one when it proved that it still is; after a few seconds at the latest, and at once when
    /// its task is cancelled or the app is not in front, where nothing is asked; the tries go on.
    public func refresh() async {
        send(.connections(.tryAll))

        guard state.isThere, isConnecting else {
            return
        }

        await refreshing.wait(atMost: Self.refreshLimit, by: timing)
    }

    /// How long `refresh()` waits at most.
    static let refreshLimit = Duration.seconds(5)

    /// Whether a machine is being connected to, its Zutto hands over, or a machine that is connected is still asked
    /// whether it is.
    private var isConnecting: Bool {
        machines.contains { machine in
            switch machine.standing {
            case .connecting, .updating: true
            case .connected: state.connections.records[machine.id]?.phase == .doubted
            case .troubled: false
            }
        }
    }

    /// Sets a list that is broken or a newer app's aside, without deleting it, and begins anew with what can be read.
    /// A list the phone only does not hand out now is read again, and never set aside.
    public func startOver() {
        send(.machines(.startOver))
    }

    /// Returns once nothing is asked of the keychain any more. For tests.
    func whenTheKeychainIsQuiet() async {
        await kept.whenQuiet()
        await push.whenQuiet()
    }

    /// An id for a new machine.
    func newMachineID() -> Machine.ID {
        Machine.ID(rawValue: makeID().uuidString)
    }

    /// An id for a new workspace or tab, as a machine's catalog takes one: a UUID as
    /// uppercase text.
    func newListID() -> String {
        makeID().uuidString
    }

    /// Takes one action at a time: it runs the reducer, then carries out the effects.
    /// An action that one of those sends waits, and is taken when they are done. All
    /// of them are taken before the outermost `send` returns, and the objects say what
    /// came of them by then.
    ///
    /// Writing the objects tells whoever observes them, and what they send in answer
    /// waits as well: it is taken once the objects are written, and they are written
    /// again after it. So no writing ever starts inside another.
    func send(_ action: MobileAction) {
        waiting.append(action)

        guard !isTaking else {
            return
        }

        isTaking = true

        defer {
            isTaking = false
            afterSend()
        }

        repeat {
            while !waiting.isEmpty {
                take(waiting.removeFirst())
            }

            showing.show(state, in: self)

            // The number on the icon is the lists' own, which are made as they are shown.
            if state.push.isOn, state.push.counted != showing.needsYou {
                waiting.append(.push(.counted(showing.needsYou)))
            }
        } while !waiting.isEmpty

        for gone in messages.forget(where: { state.isKnownToBeGone($0, from: $1) }) {
            sender.stop(gone)
        }

        if refreshing.isAnyoneWaiting, !(state.isThere && isConnecting) {
            refreshing.letGo()
        }
    }

    /// Where the state and the connections that carry it out differ; nothing when
    /// they agree. For tests.
    var disagreements: [String] {
        connections.disagreements(with: state.connections, machines: state.machines.records, isThere: state.isThere)
            + agents.disagreements(with: state.catalog)
            + tabs.disagreements(with: state.tab, inputTaker: state.inputTaker)
    }

    /// Has a machine asked once whoever is in the middle of this turn is done.
    private func askSoon(_ machine: Machine.ID) {
        Task { [weak self] in
            guard let self else {
                return
            }

            send(.askNow(machine, at: timing.now))
        }
    }

    private func holdBackgroundTime() {
        background.begin { [weak self] in
            self?.send(.backgroundTimeEnds)
        }
    }

    private func take(_ action: MobileAction) {
        beforeTaking(action)

        for effect in mobileReduce(state: &state, action: action) {
            switch effect {
            case .machines(let effect): kept.execute(effect)
            case .connections(let effect): connections.execute(effect)
            case .lists(let effect): lists.execute(effect)
            case .catalog(let effect): agents.execute(effect) { state.machines.record($0)?.system }
            case .presence(.holdBackgroundTime): holdBackgroundTime()
            case .presence(.giveBackBackgroundTime): background.end()
            case .presence(.tellOfTheNetwork): timing.onWake()
            case .tab(let effect): tabs.execute(effect)
            case .push(let effect): push.execute(effect)
            case .askSoon(let machine): askSoon(machine)
            }
        }
    }
}
