//
//  PlayedTabClients.swift
//  ZuttoEngine
//

internal import ZuttoClient
internal import ZuttoProtocol

/// Makes the client of each attach in a made-up store: a played session that paints
/// a recorded screen in the size it is told and echoes what is typed. What a tab's
/// terminal is covered with comes from here as its cause: a session another Zutto
/// shows refuses the attach, one that does not answer never paints, and one that
/// fails is lost as it attaches.
final class PlayedTabClients: TabClientMaking {
    /// What each tab's terminal shows; a shell where nothing is said.
    var screens: [WorkspaceTab.ID: PreviewScreen] = [:]

    /// What runs in the tabs of a demo, for as long as the store is there: a tab that is
    /// opened again shows what it showed.
    var programs: [WorkspaceTab.ID: any PlayedProgram] = [:]

    /// Makes what runs in a tab that has nothing yet, as a new one; `nil`: a preview's recorded
    /// screen does, new for each attach.
    var makeProgram: (WorkspaceTab.ID) -> (any PlayedProgram)? = { _ in nil }

    /// The tabs another Zutto shows: their sessions refuse an attach that does not
    /// take them back.
    var shownElsewhere: Set<WorkspaceTab.ID> = []

    /// The tabs whose sessions say nothing when they are attached to.
    var silent: Set<WorkspaceTab.ID> = []

    /// What an attach to a tab's session is lost with, at once.
    var losses: [WorkspaceTab.ID: SessionLoss] = [:]

    /// Whether the machine says of a closed attach's program that it read everything.
    var endsInOrder = true

    /// Called when a tab was taken back from the other Zutto that showed it.
    var onTakenBack: (WorkspaceTab.ID) -> Void = { _ in }

    /// The clients that are not forgotten, by the number of their attach, and each
    /// one's tab.
    private var clients: [Int: (tab: WorkspaceTab.ID, client: PlayedTabClient)] = [:]

    /// The client of the attach a tab has now.
    func client(of tab: WorkspaceTab.ID) -> PlayedTabClient? {
        clients.filter { $0.value.tab == tab && $0.value.client.loss == nil && !$0.value.client.isClosed }
            .max { $0.key < $1.key }?
            .value.client
    }

    private func program(in tab: WorkspaceTab.ID) -> any PlayedProgram {
        if let program = programs[tab] {
            return program
        }

        if let program = makeProgram(tab) {
            programs[tab] = program

            return program
        }

        // Only previews have tabs that nothing was given to run in, and a Release build has none of them.
        #if DEBUG
        return RecordedProgram(screens[tab] ?? .shell)
        #else
        return DemoShell(at: DemoShell.Place(machine: "", user: "", home: "/", directory: "/"), rows: [])
        #endif
    }

    func client(for attach: TabAttach) -> any ShellRelaying {
        let client = PlayedTabClient(running: program(in: attach.tab))

        clients[attach.number] = (attach.tab, client)

        if attach.takingBack, shownElsewhere.remove(attach.tab) != nil {
            onTakenBack(attach.tab)
        }

        if shownElsewhere.contains(attach.tab) {
            client.lose(.replaced)
        } else if let loss = losses[attach.tab] {
            client.lose(loss)
        } else if silent.contains(attach.tab) {
            client.isSilent = true
        }

        return client
    }

    func endedInOrder(attach: Int, within time: Duration) async -> Bool {
        endsInOrder
    }

    func forget(attach: Int) {
        clients[attach] = nil
    }
}

/// The session side of one attach, played: it paints its screen when a terminal is
/// attached, draws it anew when the size changes, as a program that has the whole
/// screen does, and echoes what is typed.
final class PlayedTabClient: ShellRelaying {
    let outputs: AsyncStream<RelayOutput>

    private(set) var loss: SessionLoss?
    private(set) var isClosed = false

    let isRunning = true
    let processes: ShellProcesses? = nil
    let isOnThisMac = false
    let reconnectsWhenLost = true

    /// Whether the session says nothing, so that no paint ever comes.
    var isSilent = false

    private let continuation: AsyncStream<RelayOutput>.Continuation
    private let program: any PlayedProgram
    private var size = TerminalSize(cols: 80, rows: 24, cellWidth: 0, cellHeight: 0)

    /// How often the session was told another size.
    private(set) var resizes = 0
    private var isPainted = false

    init(running program: any PlayedProgram) {
        (outputs, continuation) = AsyncStream.makeStream(of: RelayOutput.self)
        self.program = program
    }

    /// The session goes away without the tab's doing, for this reason.
    func lose(_ loss: SessionLoss) {
        guard self.loss == nil, !isClosed else {
            return
        }

        self.loss = loss
        continuation.finish()
    }

    /// The session's shell ended by itself.
    func endShell() {
        continuation.yield(.shellExited(code: 0))
    }

    func start(_ start: ShellStart) {}

    func write(_ bytes: ArraySlice<UInt8>) {
        guard isPainted else {
            return
        }

        program.type(bytes)
        draw()
    }

    func resize(to size: TerminalSize) {
        guard size.cols != self.size.cols || size.rows != self.size.rows else {
            return
        }

        self.size = size
        resizes += 1

        draw()
    }

    func restyle(_ colors: WindowColors, ifChanged: Bool) {}

    func attach() {
        guard !isSilent else {
            return
        }

        isPainted = true

        program.onChange = { [weak self] in
            self?.draw()
        }

        continuation.yield(.painted(.played(cols: size.cols, rows: size.rows, bytes: program.drawn(cols: size.cols, rows: size.rows))))
    }

    func detach() {}

    func show(_ bytes: [UInt8]) {}

    func clearProgramStatus() {}

    func giveBack(_ bytes: Int) {}

    func terminate() {}

    func close() {
        isClosed = true
        continuation.finish()
    }

    /// The session's program draws its screen, once somebody sees it.
    private func draw() {
        guard isPainted else {
            return
        }

        let bytes = program.drawn(cols: size.cols, rows: size.rows)

        continuation.yield(.shellPrinted(bytes, read: bytes.count))
    }
}
