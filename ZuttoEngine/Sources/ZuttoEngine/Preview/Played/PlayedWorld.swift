//
//  PlayedWorld.swift
//  ZuttoEngine
//

internal import CryptoKit
internal import Foundation
internal import ZuttoClient
internal import ZuttoProtocol
internal import ZuttoSSH

/// Everything a made-up store reaches the outside through, played: its machines,
/// each with a Zutto of its own, files and a keychain in memory, keys without a
/// chip, and time that can be skipped. The store over it is the real one, with every
/// handler it has for real: what it shows is what the engine makes of what the
/// played machines do.
///
/// A store begins with its first picture. The played machines' first answers are
/// told to it before it is handed out, as the actions they come to, so that a
/// preview never begins empty; the store's own handlers then meet the machines, a few
/// turns later, and come to the same. A test holds that for every scene.
final class PlayedWorld {
    let ssh = PlayedSSH()
    let timing = PlayedTiming()
    let tabs = PlayedTabClients()

    private(set) var machines: [PlayedMachine] = []

    /// The store the world is played for.
    private(set) weak var store: ZuttoStore?

    /// The system's notifications and Apple's token: the person allows what they are asked
    /// for, where nothing else is said.
    let notifications = FakeNotifications()

    /// What a machine does that the person adds.
    private let adding: PreviewOutcome

    private let isDemo: Bool

    /// What the next change is refused with, by whichever machine is asked first.
    var refusal: String?

    /// What every change is refused with, where that is so.
    var refusesEverything: String?

    /// Counted up whenever a played machine heard or said something, or the store
    /// took an action: a world in which it stands still is settled.
    private(set) var activity = 0

    private var ids = 0

    /// The made-up terminal the world was made for, if it was made for one
    /// (`PlayedWorld+Terminal.swift`), and what stands in for a surface until one
    /// shows it.
    var staged: StagedTerminal?
    let standIn = FakeTerminals()

    /// The moment the world was made, by the machines' clocks.
    let began = Date()

    init(adding: PreviewOutcome, isDemo: Bool = false) {
        self.adding = adding
        self.isDemo = isDemo

        if isDemo {
            tabs.makeProgram = { [weak self] in
                self?.demoProgram(in: $0)
            }
        }
    }

    /// The machine of an id.
    func machine(_ id: Machine.ID) -> PlayedMachine? {
        machines.first { $0.id == id }
    }

    /// An id that is the same in every run: the next of this world.
    func makeID() -> UUID {
        ids += 1

        return UUID(uuidString: "00000000-0000-4000-8000-" + String(format: "%012d", ids)) ?? UUID()
    }

    // MARK: A store

    /// A made-up store of these machines, with its first picture.
    ///
    /// - Parameters:
    ///   - storage: Whether the list of machines is kept. A list that cannot be
    ///     read shows no machine.
    ///   - hasUsableKey: Whether this phone's key can be used.
    ///   - unfinished: Where what the person did not finish is kept.
    ///   - isDemo: Whether it is the app's demo, in which a tab runs something that answers
    ///     (`PlayedWorld+Demo.swift`).
    static func store(
        _ machines: [PreviewMachine],
        storage: Storage,
        hasUsableKey: Bool,
        adding: PreviewOutcome,
        unfinished: any UnfinishedFiling = FakeUnfinishedFiles(),
        isDemo: Bool = false
    ) -> ZuttoStore {
        let world = PlayedWorld(adding: adding, isDemo: isDemo)

        let records = machines.map { world.play($0) }
        let hosts = world.machines.compactMap { world.keptHost(of: $0) }

        let files = FakeKeptFiles()

        files.files[.machines] = try? KeptFormat.bytes(of: MachinesFile(records))
        files.files[.knownHosts] = try? KeptFormat.bytes(of: KnownHostsFile(hosts))

        switch storage {
        case .ready:
            break

        case .notSaved:
            files.failsToWrite = true

        case .notReadableNow:
            files.closed = [.machines]

        case .unreadable(let isFromANewerApp):
            files.files[.machines] = Data((isFromANewerApp ? #"{"format":2,"machines":[]}"# : "{").utf8)
        }

        // A key of the phone's own kind is one a keychain in memory cannot use.
        let key = P256.Signing.PrivateKey()
        let signer = SSHSigner(p256: key)
        let line = signer.publicKey + " Zutto on iPhone, 2026-12-24"
        let kept = KeptKey(kind: hasUsableKey ? .software : .secureEnclave, key: key.rawRepresentation, public: line)
        let installation = "5A770000-0000-4000-8000-000000000001"

        let keychain = FakeKeychain([
            .phoneKey: (try? KeptFormat.bytes(of: kept)) ?? Data(),
            .installation: (try? KeptFormat.bytes(of: KeptInstallation(id: installation))) ?? Data(),
        ])

        let store = ZuttoStore(services: world.services(files: files, unfinished: unfinished, keychain: keychain, signer: hasUsableKey ? signer : nil))

        world.store = store

        world.notifications.onToken = { [weak store] in
            store?.took(notificationToken: $0)
        }

        store.played = world

        #if DEBUG
        store.madeUp = PreviewDirector(world)
        #endif

        store.beforeTaking = { [weak world] action in
            world?.heard(action)
        }

        // What the keychain will answer, a moment later.
        store.send(.machines(.keyRead(hasUsableKey ? .found(line) : .unreadable(isFromANewerApp: false))))
        store.send(.machines(.installationRead(.found(installation))))

        if storage == .notSaved {
            store.send(.machines(.wrote(.machines, succeeded: false)))
        }

        world.tabs.onTakenBack = { [weak world] tab in
            world?.machine(tab.machine)?.agent.happen(.status([:], windows: [tab.session: installation]))
        }

        store.becameActive()

        // Without a key no machine is asked, so none answered.
        guard hasUsableKey else {
            return store
        }

        for machine in world.machines where store.state.machines.record(machine.id) != nil {
            world.begin(machine, in: store)
        }

        return store
    }

    private func services(files: FakeKeptFiles, unfinished: any UnfinishedFiling, keychain: FakeKeychain, signer: SSHSigner?) -> EngineServices {
        var times = ConnectionTimes()

        // A played machine that says nothing says nothing for good: no limit ends
        // what a preview shows.
        times.run = .seconds(100_000_000)
        times.agentHello = .seconds(100_000_000)

        // A tab that attaches again does so at once.
        var tabTimes = TabTimes()

        tabTimes.reattach = .zero

        return EngineServices(
            files: files,
            unfinished: unfinished,
            keychain: keychain,
            keys: MemoryKeys(),
            ssh: ssh,
            limits: SSHLimits(),
            times: times,
            timing: timing,
            background: FakeBackgroundTime(),
            network: FakeNetworkWatch(),
            pushServer: FakePushServer(),
            pushApp: PushApp(identifier: "made up", environment: .sandbox),
            notifications: isDemo ? NoNotifications() : notifications,
            pushTokens: isDemo ? NoNotifications() : notifications,
            tabClients: tabs,
            tabTimes: tabTimes,

            // Nobody asks a played machine every few seconds whether it is still
            // there: a store that is only looked at does no work.
            // The limits for an answer are as long: their watch steps a quarter of the
            // shortest.
            agentTimes: CatalogHandler.Times(tries: 1, answer: .seconds(100_000_000), reconnects: .never, heartbeat: nil, pingAnswer: .seconds(100_000_000)),
            signer: signer,
            makeID: { [weak self] in self?.makeID() ?? UUID() },
            today: { [began] in began },
            timeZone: .gmt,
            deviceName: "iPhone",
            build: isDemo ? AppBuild(bundle: .main) : AppBuild(version: "0.1.9", number: "1", commit: "made up", reachesDebugAgents: true),
            agents: .debug,
            isMadeUp: true,
            isDemo: isDemo
        )
    }

    // MARK: The machines

    /// Makes the played machine of a made-up one.
    ///
    /// - Returns: The machine as the phone keeps it.
    private func play(_ machine: PreviewMachine) -> MachineRecord {
        let id = Machine.ID(rawValue: makeID().uuidString)
        let host = host(called: machine.name)
        let user = "kim"
        let home = machine.system == .mac ? "/Users/" + user : "/home/" + user
        let cause = PlayedCause(of: machine.standing, on: machine.system)

        // A connected machine has a list, and so has one whose Zutto hands over.
        let isFollowed = machine.standing == .connected || cause.wasFollowed
        let items = machine.items ?? (isFollowed ? [] : nil)
        let made = PlayedCatalog(items ?? [], home: home, now: began) { makeID().uuidString }
        let agent = PlayedZutto(catalog: made.catalog)

        agent.hasShells = isDemo
        agent.statuses = made.statuses
        agent.titles = made.titles
        agent.facts = made.facts
        agent.endsAtLogout = machine.endsAtLogout
        agent.telling = machine.telling

        // The first answers are told to the store as it is made, so the tries the
        // engine makes by itself behind them wait.
        agent.answers = 0

        let played = PlayedMachine(id: id, host: host, system: machine.system, cause: cause, agent: agent, hadAList: items != nil)

        keep(played, answering: 0)

        for (session, tab) in made.demos {
            tabs.programs[WorkspaceTab.ID(machine: id, session: session)] = demoProgram(tab, in: session, of: played)
        }

        tabs.screens.merge(made.screens.map { (WorkspaceTab.ID(machine: id, session: $0.key), $0.value) }) { $1 }

        return MachineRecord(id: id, name: machine.name, host: host, port: 22, user: user, system: machine.system)
    }

    /// Takes a played machine in, with what it does now.
    ///
    /// - Parameter answers: How many logins that fail it answers before the rest
    ///   wait.
    func keep(_ machine: PlayedMachine, answering answers: Int) {
        if !machines.contains(where: { $0 === machine }) {
            machines.append(machine)
        }

        machine.agent.answer = machine.cause.agent

        machine.agent.onActivity = { [weak self] in
            self?.activity += 1
        }

        machine.agent.onTest = { [weak self, id = machine.id] in
            self?.store?.send(.push(.testArrived(id)))
        }

        machine.agent.takeRefusal = { [weak self] in
            defer {
                self?.refusal = nil
            }

            return self?.refusal ?? self?.refusesEverything
        }

        let host = machine.host
        let refusesToRun = machine.cause.refusesToRun

        ssh[host] = PlayedSSH.Host(
            hostKey: ssh[host]?.hostKey ?? PlayedMachine.hostKey(of: host),
            login: machine.cause.login,
            answers: answers
        ) { [weak self] link in
            // A played machine that is there answers whoever asks whether it is.
            link.proveAlways(true)

            // A machine that takes no more programs says so once for each time it
            // is asked, as it answers a login.
            if refusesToRun {
                if answers > 0 {
                    link.willRun(.trouble(.channelRefused))
                }

                link.holdRuns()
            }

            link.proveAlways(true)

            link.play { line, program in
                let heard = program.heard()

                // What keeps a file ends once it has it, a moment after the last piece.
                if line.hasPrefix("sh -c " + FileStaging.script.shellQuoted) {
                    program.willSayItsEnd()
                }

                Task { @MainActor in
                    self?.run(line, as: program, hearing: heard, on: host)
                }
            }
        }
    }

    /// The host key the phone keeps for a machine's place, as the machine's cause
    /// has it.
    private func keptHost(of machine: PlayedMachine) -> KnownHost? {
        switch machine.cause.keptKey {
        case .same: KnownHost(host: machine.host, port: 22, key: PlayedMachine.hostKey(of: machine.host).line)
        case .other: KnownHost(host: machine.host, port: 22, key: PlayedMachine.hostKey(of: machine.host, changed: true).line)
        case .none: nil
        }
    }

    /// A made-up host for a machine of this name, another one for each machine.
    private func host(called name: String) -> String {
        let letters = name.lowercased().unicodeScalars.map { scalar in
            ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar) ? Character(scalar) : "-"
        }

        let word = String(letters).split(separator: "-").joined(separator: "-")
        let first = (word.isEmpty ? "machine" : word) + ".example"
        var host = first
        var number = 1

        while machines.contains(where: { $0.host == host }) {
            number += 1
            host = first.replacingOccurrences(of: ".example", with: "-\(number).example")
        }

        return host
    }

    /// A program was run on a link to the machine at a host. Only the agent's
    /// program is played, and what keeps a file there.
    private func run(_ line: String, as program: FakeSSHProgram, hearing heard: AsyncStream<[UInt8]>, on host: String) {
        activity += 1

        if line.hasPrefix("sh -c " + FileStaging.script.shellQuoted) {
            let system = machines.first { $0.host == host }?.system ?? .linux

            keep(as: program, hearing: heard, words: line.split(separator: " ").suffix(4).map(String.init), on: system)

            return
        }

        guard line.hasSuffix(" " + DaemonProgram.connectWord) || line.hasSuffix(" " + DaemonProgram.connectWord + "'"),
              let machine = machines.first(where: { $0.host == host }) else {
            return
        }

        machine.agent.serve(program, hearing: heard)
    }

    /// Plays the program that keeps a file: it hears as many bytes as it was told, and
    /// says a path.
    private func keep(as program: FakeSSHProgram, hearing heard: AsyncStream<[UInt8]>, words: [String], on system: MachineSystem) {
        // `zutto-image <extension> <bytes> <token>`, and `file` behind it for one that is
        // no image.
        let words = words.last == "file" ? Array(words.dropLast()) : Array(words.dropFirst())

        guard words.count == 3, let bytes = Int(words[1]) else {
            return
        }

        Task {
            var arrived = 0

            if bytes > 0 {
                for await chunk in heard {
                    arrived += chunk.count

                    if arrived >= bytes {
                        break
                    }
                }
            }

            guard arrived >= bytes else {
                program.end(.exited(74))

                return
            }

            let folder = system == .mac ? "/private/tmp" : "/run/user/1000"

            program.output(Array("\(folder)/zutto-images/image-\(words[2]).\(words[0])\n".utf8))
            program.end(.exited(0))
        }
    }

    // MARK: The first picture

    /// Tells the store what a machine's first answers come to, as the actions its
    /// own handlers will say again once they met the machine.
    func begin(_ machine: PlayedMachine, in store: ZuttoStore) {
        guard let connection = store.connections.connection(of: machine.id) else {
            return
        }

        let cause = machine.cause
        let catalog = machine.id.catalog
        let shown = PlayedMachine.hostKey(of: machine.host)

        // The list it had before whatever is wrong now.
        if machine.hadAList {
            tellTheList(of: machine, to: store)
        }

        /// The machine did not take the login.
        func fail(with trouble: SSHTrouble) {
            connection.kept = trouble.waitsForThePerson ? trouble : nil
            connection.report(.failed(trouble))
            store.send(.catalog(.unreachable(catalog, PlayedCause.said(of: trouble))))
        }

        /// The agent is being connected to again, as after a return to the app.
        func connectAgain() {
            guard machine.hadAList else {
                return
            }

            store.send(.catalog(.left(catalog)))
            store.send(.catalog(.returned(catalog)))
        }

        switch (cause.keptKey, cause.login) {
        case (_, .holds):
            connectAgain()

        case (.none, _):
            fail(with: .unknownHostKey(shown))

        case (.other, _):
            fail(with: .otherHostKey(shown: shown, kept: PlayedMachine.hostKey(of: machine.host, changed: true)))

        case (.same, .fails(let trouble)):
            fail(with: trouble)

        case (.same, .takes):
            connection.keep(ssh.linkNow(to: machine.host))

            if cause.refusesToRun {
                connection.notRun = .channelRefused
                connection.report(.notRun(.channelRefused))
            }

            if case .holds = cause.agent {
                connectAgain()
            }

            if let said = cause.said {
                store.send(.catalog(.unreachable(catalog, said)))
            }
        }
    }

    /// Tells the store a machine's agent as one that answered and told its catalog.
    private func tellTheList(of machine: PlayedMachine, to store: ZuttoStore) {
        let catalog = machine.id.catalog
        let agent = machine.agent

        store.send(.catalog(.connected(catalog, seed: makeID(), build: .debug, greeting: agent.greeting)))

        guard let subscription = store.state.catalog?.machines[catalog]?.subscription else {
            return
        }

        store.send(.catalog(.told(catalog, agent.snapshot)))

        if let facts = agent.factsEvent {
            store.send(.catalog(.told(catalog, facts)))
        }

        store.send(.catalog(.replied(catalog, .done(id: subscription, revision: agent.catalog.revision))))
    }

    // MARK: What the person does

    /// The store takes an action. What the person asks of a machine themselves is
    /// answered by the played machine, also where its tries by itself wait; and a
    /// machine the person adds or changes is played from then on.
    private func heard(_ action: MobileAction) {
        activity += 1

        switch action {
        case .connections(.tryAgain(let id)):
            wake(id)

        case .connections(.tryAll):
            machines.map(\.id).forEach(wake)

        case .connections(.trust(let question)):
            wake(question.machine)

        case .tab(.tryAgain(let tab)):
            wake(tab.machine)

        case .machines(.add(let id, let draft)), .machines(.change(let id, to: let draft)):
            guard let record = draft.record(id: id) else {
                break
            }

            listed(record)

        case .tab(.surfaceAppeared(let surface, let tab, _)):
            stage(tab, on: surface)

        case .tab(.painted(let attach)):
            painted(attach)

        // A machine whose key counts as trusted before is trusted as it asks.
        case .connections(.reported(let id, _, .failed(.unknownHostKey(let shown)), _)):
            guard machine(id)?.trustsItself == true else {
                break
            }

            store?.send(.connections(.trust(HostKeyQuestion(machine: id, showing: shown.line))))

        default:
            break
        }
    }

    /// Somebody asks for a machine themselves: whatever of it waits is answered as
    /// the machine answers now.
    func wake(_ id: Machine.ID) {
        guard let machine = machine(id) else {
            return
        }

        ssh.wake(machine.host)
        machine.agent.wake()

        if machine.cause.refusesToRun, let link = ssh.link(to: machine.host), link.running > 0 {
            link.start(.trouble(.channelRefused))
        }
    }

    /// The person added a machine, or changed one: it is played as the world was
    /// told that an added one does, unless it is reached where a played one is.
    private func listed(_ record: MachineRecord) {
        guard !machines.contains(where: { $0.id == record.id && $0.host == record.host }) else {
            return
        }

        var cause = PlayedCause()

        switch adding {
        case .connects, .asksForHostKey:
            break

        case .staysConnecting:
            cause.login = .holds

        case .refusesKey:
            cause.login = .fails(.loginRefused)
        }

        // At a host that is played already there is one machine, whatever number of
        // times it is listed: its Zutto has the workspaces it had, also for a machine
        // that was removed and is added again. While it is listed under another name,
        // it goes on doing what it does.
        // In the demo one that is given another address is the same machine there: a new one in its
        // place would look as if everything on it was lost.
        let there = machines.first { $0.host == record.host } ?? (isDemo ? machines.first { $0.id == record.id } : nil)
        let isListed = there.map { store?.state.machines.record($0.id) != nil } ?? false

        if let there, isListed {
            cause = there.cause
        }

        let agent = there?.agent ?? newAgent(for: record)

        if let there {
            let screens = tabs.screens.filter { $0.key.machine == there.id }

            tabs.screens.merge(screens.map { (WorkspaceTab.ID(machine: record.id, session: $0.key.session), $0.value) }) { $1 }

            for (tab, program) in tabs.programs where tab.machine == there.id {
                tabs.programs[WorkspaceTab.ID(machine: record.id, session: tab.session)] = program
            }
        }

        let machine = PlayedMachine(id: record.id, host: record.host, system: record.system, cause: cause, agent: agent, hadAList: false)

        machine.trustsItself = adding == .connects
        agent.answers = max(agent.answers, 1)
        machines.removeAll { $0.id == record.id || ($0 === there && !isListed) }
        keep(machine, answering: 1)
    }

    /// Zutto on a machine the person added at a host nobody played yet: with one
    /// workspace of one tab.
    private func newAgent(for record: MachineRecord) -> PlayedZutto {
        let home = record.system == .mac ? "/Users/" + record.user : "/home/" + record.user
        let made = PlayedCatalog([.workspace("", tabs: [PreviewTab("zsh")])], home: home, now: began) { makeID().uuidString }
        let agent = PlayedZutto(catalog: made.catalog)

        agent.hasShells = isDemo
        agent.titles = made.titles
        agent.facts = made.facts
        tabs.screens.merge(made.screens.map { (WorkspaceTab.ID(machine: record.id, session: $0.key), $0.value) }) { $1 }

        return agent
    }

    // MARK: What happens there

    /// A machine does something else from now on, and the engine finds out as it
    /// would: a link that is there ends, and the machine is tried.
    func set(_ standing: Standing, of id: Machine.ID) {
        guard let machine = machine(id), let store else {
            return
        }

        let before = machine.cause

        machine.cause = PlayedCause(of: standing, on: machine.system)

        // A key the phone keeps is not forgotten: a machine can only show another.
        if machine.cause.keptKey != .same {
            ssh[machine.host]?.hostKey = PlayedMachine.hostKey(of: machine.host, changed: true)
        } else if before.keptKey != .same {
            ssh[machine.host]?.hostKey = store.state.machines.hostKey(at: HostPlace(host: machine.host, port: 22)).flatMap(SSHHostKey.init(line:))
                ?? PlayedMachine.hostKey(of: machine.host)
        }

        keep(machine, answering: 1)

        // An agent that hands over ends its connections, and the link stays: what
        // it ended them with is its first answer, and the next program waits.
        if case .handsOver = machine.cause.agent, ssh.link(to: machine.host) != nil {
            machine.agent.answers = 0
            machine.agent.retire()

            return
        }

        machine.agent.answers = 1

        // What the machine does with a login is another thing now: a link that is
        // there is one to the machine as it was. With the login as it was, only the
        // agent's connections end.
        let isReachedAsBefore = before.login == machine.cause.login
            && before.keptKey == machine.cause.keptKey
            && before.refusesToRun == machine.cause.refusesToRun

        if isReachedAsBefore {
            machine.agent.retire()
        } else {
            ssh.link(to: machine.host)?.tell(.ended(.machineClosed))
        }

        wake(id)
        store.tryAgain(id)
    }

    /// Returns once the played machines and the store have nothing more to say to
    /// each other for now: what was asked is answered, and what a machine did was
    /// found out. What waits for time to pass still waits.
    func settle() async {
        let end = ContinuousClock.now + .seconds(5)
        var quiet = 0
        var last = activity

        while quiet < 4, ContinuousClock.now < end {
            for _ in 0..<8 {
                await Task.yield()
            }

            try? await Task.sleep(for: .milliseconds(1))

            quiet = activity == last ? quiet + 1 : 0
            last = activity
        }
    }
}
