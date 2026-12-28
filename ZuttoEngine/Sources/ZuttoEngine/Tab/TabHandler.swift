//
//  TabHandler.swift
//  ZuttoEngine
//

internal import ZuttoClient

/// Carries out what the open tab asks for: it owns each attach's client and, through
/// the terminal's library, its shell and its view. What they report comes back as
/// actions, each under the number of its attach.
///
/// What is typed never goes through the state: a key or a text a screen sends is
/// handed to the shell of the attach that takes input, or refused and counted here,
/// and what the system's keyboard types is refused and counted where every attach's
/// typing ends (`TabSession.write`).
///
/// It keeps two attaches at most: the open tab's, which connects or is attached, and
/// the one whose view is the picture on screen, which can be an earlier one. The
/// state says the same (`disagreements`).
final class TabHandler {
    /// One attach: its session, and the shell with its view.
    struct Attach {
        let tab: WorkspaceTab.ID
        let session: TabSession
        let shell: any TabShelling

        /// Whether its connection was let go of. Its view may stay, as the picture.
        var isLetGo = false
    }

    /// Receives what the attaches report.
    var onAction: (TabAction) -> Void = { _ in }

    /// Called when another attach takes input, or none does any more.
    var onInputTaker: () -> Void = {}

    /// Receives the messages that may not have arrived, and those that did. They go to
    /// where the messages are (`Messages`) and not through the state, as nothing typed
    /// does; that keys are in doubt is an action.
    var onDoubted: ([Message.ID]) -> Void = { _ in }
    var onSettled: ([Message.ID]) -> Void = { _ in }

    /// The terminal's object of a tab, when anyone holds one: what is counted and
    /// measured outside the state is written into it.
    var terminal: (WorkspaceTab.ID) -> TabTerminal? = { _ in nil }

    let clients: any TabClientMaking
    let times: TabTimes
    let timing: any RetryTiming

    /// How long a link that is doubted has to prove itself, as the machines'
    /// connections were given it: a part of how long a link that stopped carrying
    /// takes to be found out (`TabTimes.foundOut`).
    let proof: Duration

    /// What makes the views of each surface in sight, as the surface brought it.
    private(set) var makers: [Int: any TerminalShowing] = [:]

    /// The attaches there are.
    var attaches: [Int: Attach] = [:]

    /// The attach whose painted view is the picture.
    var picture: Int?

    /// The attach that takes what is typed.
    var inputTaker: Int?

    /// The tab the person has turned away from, while the screen is on its way to another
    /// (`TabSession.refusesKeys`). It goes past the state, as all that is about keys.
    private(set) var turnedFrom: WorkspaceTab.ID?

    /// The attaches that were let go of with something typed that is not settled,
    /// whose machine is asked how their program ended.
    var verdicts: [Int: Task<Void, Never>] = [:]

    /// The waits under way: before an attach, and until one is slow. Each ends with
    /// what made it needless: the wait before an attach with the next attach, and an
    /// attach's own with its paint or its end.
    private var reattaching: Task<Void, Never>?
    private var slowing: [Int: Task<Void, Never>] = [:]

    init(clients: any TabClientMaking, timing: any RetryTiming, times: TabTimes, proof: Duration) {
        self.clients = clients
        self.timing = timing
        self.times = times
        self.proof = proof
    }

    func execute(_ effect: TabEffect) {
        switch effect {
        case .attach(let attach):
            reattaching?.cancel()
            reattaching = nil
            begin(attach)

        case .letGo(let number):
            isNoLongerSlow(number)
            letGo(number)

        case .place(let number, let surface):
            isNoLongerSlow(number)
            place(number, in: surface)

        case .move(let surface):
            if let attach = picture.flatMap({ attaches[$0] }) {
                put(attach, into: surface)
            }

        case .dropPicture:
            dropPicture()

        case .takeInput(let number):
            inputTaker = number

            for attach in attaches.values {
                attach.session.takesInput = attach.session.number == number
            }

            onInputTaker()

        case .attachLater(let tab):
            reattaching?.cancel()
            reattaching = Task { [timing, wait = times.reattach] in
                guard (try? await timing.sleep(for: wait)) != nil, !Task.isCancelled else {
                    return
                }

                onAction(.attachDue(tab))
            }

        case .slowLater(let number):
            slowing[number] = Task { [timing, wait = times.slow] in
                guard (try? await timing.sleep(for: wait)) != nil, !Task.isCancelled else {
                    return
                }

                slowing[number] = nil
                onAction(.slow(attach: number))
            }

        case .putAwaySoon:
            Task {
                onAction(.putAwayDue)
            }
        }
    }

    /// An attach painted or is over: nothing says later that it is slow.
    private func isNoLongerSlow(_ number: Int) {
        slowing.removeValue(forKey: number)?.cancel()
    }

    /// Ends everything, as the store goes.
    func stop() {
        reattaching?.cancel()
        reattaching = nil

        for number in slowing.keys.sorted() {
            isNoLongerSlow(number)
        }

        for number in attaches.keys.sorted() {
            letGo(number)
        }

        // What the machine still says of an attach reaches nobody.
        verdicts = [:]
        dropPicture()
        makers = [:]
    }

    // MARK: The surfaces

    /// A surface comes into sight, with what makes its views. Said before the state
    /// is told, so that an attach for the surface finds it.
    func surface(_ surface: Int, isShownBy terminals: any TerminalShowing) {
        makers[surface] = terminals

        // Whatever became of the way to another tab: what comes into sight takes keys.
        takeKeysAgain()
    }

    /// A surface goes out of sight. Said before the state is told: nothing attaches
    /// for a surface that goes.
    func surfaceWent(_ surface: Int) {
        makers[surface] = nil
    }

    // MARK: What a screen sends

    /// The attach of a tab that takes input now, by its number; `nil` when none does, as
    /// while its connection proves itself.
    func attachTakingInput(in tab: WorkspaceTab.ID) -> Int? {
        guard let number = inputTaker, let attach = attaches[number], attach.tab == tab, attach.session.takesInput else {
            return nil
        }

        return number
    }

    /// Refuses the keys of a tab from now on, or takes them again.
    func refuseKeys(_ refuses: Bool, in tab: WorkspaceTab.ID) {
        if refuses {
            turnedFrom = tab
        } else if turnedFrom == tab {
            turnedFrom = nil
        }

        for attach in attaches.values {
            attach.session.refusesKeys = attach.tab == turnedFrom
        }
    }

    /// No tab is left for another any more.
    func takeKeysAgain() {
        if let turnedFrom {
            refuseKeys(false, in: turnedFrom)
        }
    }

    /// Sends a key, or text as from a keyboard, as `send` does: not from a tab the
    /// person has turned away from.
    func sendKey(to tab: WorkspaceTab.ID, _ hand: (any TabShelling) -> Void) -> Bool {
        guard turnedFrom != tab else {
            terminal(tab)?.refusedInputs += 1

            return false
        }

        return send(to: tab) { _, shell in
            hand(shell)
        }
    }

    /// Sends something through the view of the attach that takes input, if it is
    /// this tab's. Otherwise it is refused and counted, and nothing is kept.
    func send(to tab: WorkspaceTab.ID, _ hand: (TabSession, any TabShelling) -> Void) -> Bool {
        guard let attach = attachTakingInput(in: tab).flatMap({ attaches[$0] }) else {
            terminal(tab)?.refusedInputs += 1

            return false
        }

        hand(attach.session, attach.shell)

        return true
    }

    /// A page key without a modifier, which scrolls what the view shows of a shell's
    /// own screen and is a key to a program that has the whole screen: handed to the
    /// view on screen, whether or not the tab takes input, as scrolling is no typing.
    /// What the view sends for it is written where every key is (`TabSession.write`),
    /// and refused and counted there. Without a view on screen there is nothing to
    /// scroll, and it is refused as any key.
    ///
    /// - Returns: Whether the tab takes input, as for any key.
    func page(_ key: TerminalInput, in tab: WorkspaceTab.ID) -> Bool {
        guard let attach = picture.flatMap({ attaches[$0] }), attach.tab == tab else {
            terminal(tab)?.refusedInputs += 1

            return false
        }

        attach.shell.press(key, with: [])

        return attach.session.takesInput
    }

    /// Holds modifiers for the next key in every view of the tab, whichever of them is
    /// typed into, and lets the others go in all of them.
    func hold(_ held: KeyModifiers, in tab: WorkspaceTab.ID) {
        for attach in attaches.values where attach.tab == tab && attach.shell.held != held {
            attach.shell.held = held
        }
    }

    /// Gives the keyboard to the picture of this tab, or takes it away. Without a
    /// picture the wish is kept, and asserted when there is one (`put`).
    func focus(_ wanted: Bool, in tab: WorkspaceTab.ID) {
        guard let attach = picture.flatMap({ attaches[$0] }), attach.tab == tab else {
            return
        }

        attach.shell.focus(wanted)
    }
}
