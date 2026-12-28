//
//  TabTerminal.swift
//  ZuttoEngine
//

public import Observation

/// The terminal of one tab: what a key row, a message box and a notice need. One object for one tab while anyone
/// holds it. The terminal itself is `TerminalSurface`, of the library `ZuttoTerminal`: while a surface that shows
/// this object is in sight, the tab is attached to its session.
@MainActor @Observable
public final class TabTerminal: Identifiable {
    public nonisolated let id: WorkspaceTab.ID

    /// What lies over the terminal, one thing at a time; `nil` while it is attached. Leave the screen on `.gone`,
    /// not when `store.tab(id)` is `nil`, which also means "not known yet". A terminal can be `.gone` from the
    /// start, as one of a tab that was closed meanwhile: a screen that leaves by `onChange(of:)` says
    /// `initial: true`.
    public internal(set) var cover: TerminalCover?

    /// Whether there is a last picture under the cover, to dim, or nothing yet.
    public internal(set) var hasPicture: Bool

    /// Whether what is typed now is sent: never while anything covers the terminal. It can be false for up to 3 s
    /// without a cover, while a connection that was doubted is proven. What is typed meanwhile is refused and
    /// dropped, and stays dropped when the connection proves good: what was typed before the doubt arrives, what
    /// was typed in it does not, and nothing is sent late. So a screen shows by this, and by `refusedInputs`, that
    /// a key did not count.
    public internal(set) var takesInput: Bool

    /// Counts every key and text that was refused, from the system's keyboard too: a trigger for
    /// `.sensoryFeedback`. What is refused is dropped, and never sent later.
    public internal(set) var refusedInputs = 0

    /// Counts the taps with which the person went to the terminal to type there. `isFocused` turns true for more
    /// than a tap, as when the terminal has its keyboard back after a sheet: a screen with a field of its own over the
    /// terminal closes it for a tap alone.
    public private(set) var taps = 0

    /// The columns and rows there are, or `nil` while no terminal is on screen. They follow the surface's size and
    /// the font. A surface that holds less than one row or two columns changes nothing here: the session is told
    /// no such size.
    public internal(set) var grid: TerminalGrid?

    /// Keys that were typed just before the connection went, and may not have arrived; a message that may not have
    /// is told by itself (`Messages.inDoubt(in:)`), and in place of the keys that were typed beside it. Set, it means
    /// that the session printed nothing between that key and the loss, or that the app was left or the screen closed
    /// right after it and the machine did not say that its side ended the ordinary way. `nil` proves nothing: what was
    /// typed may be lost all the same, as when the session printed something else in between.
    ///
    /// After a screen that was closed it is set a few seconds later, not at once, and only when it stays so: the
    /// machine is asked how its side ended, a machine that says nothing has its connection prove itself, and one
    /// that proves itself is asked once more, seven seconds at the most. A machine that only stood still for a
    /// moment puts nothing in doubt. While the connection proves itself the tab takes no input, and that is all a
    /// screen shows of it. Once set, it is not taken back by the engine.
    ///
    /// It stays while the tab's screen is closed, and is here again when the screen is opened anew, until it is set
    /// `nil` or the tab is gone. Set `nil` once it was dealt with; no other value can be set.
    public var doubtfulInput: DoubtfulInput? {
        get {
            doubt
        }

        set {
            guard newValue == nil, doubt != nil else {
                return
            }

            store?.send(.tab(.doubtDealtWith(id)))
        }
    }

    /// Whether the terminal takes what is typed. Setting it is a wish, which is kept until the surface is in sight
    /// and while a screen pushed on top hides it. Reading gives the fact, a moment later. A text field that takes
    /// the focus takes it from here, and the wish with it; the engine itself never takes the keyboard from a field. To give it back, set this alone: the field's
    /// `@FocusState` turns false by itself, and one that is set to false in the same action takes the keyboard from
    /// the terminal again. After a sheet, a cover or a return to the app the terminal has the keyboard again if it
    /// had it before; after a message box that was opened while it did not, set it.
    public var isFocused: Bool {
        get {
            hasFocus
        }

        set {
            wantsFocus = newValue
            store?.tabs.focus(newValue, in: id)
        }
    }

    /// Modifiers for the next key, whichever keyboard it comes from: `shift` with the Return of the system's is a
    /// new line in a program that knows it. They go off by themselves after one key, all of them.
    public var heldModifiers: KeyModifiers {
        get {
            held
        }

        set {
            var newValue = newValue

            // One that is added belongs to the next key, which is not this tab's: held here, it made a `ctrl` and a
            // letter of the first key after the person came back.
            if store?.tabs.turnedFrom == id, !newValue.isSubset(of: held) {
                newValue.formIntersection(held)
                refusedInputs += 1
            }

            guard newValue != held else {
                return
            }

            held = newValue
            store?.tabs.hold(newValue, in: id)
        }
    }

    /// `ctrl` alone among `heldModifiers`.
    public var holdsControl: Bool {
        get {
            held.contains(.control)
        }

        set {
            heldModifiers = newValue ? held.union(.control) : held.subtracting(.control)
        }
    }

    /// What the state says is in doubt.
    var doubt: DoubtfulInput?

    /// Whether the terminal's view has the keyboard.
    private var hasFocus = false

    /// Whether the terminal is to have the keyboard, when it can.
    @ObservationIgnored private(set) var wantsFocus = false

    private var held: KeyModifiers = []

    @ObservationIgnored private weak var store: ZuttoStore?

    /// The store the terminal is of, for the surfaces' own calls.
    var owner: ZuttoStore? {
        store
    }

    /// The store of a made-up terminal, which nobody else holds; `nil` for every other.
    @ObservationIgnored var kept: ZuttoStore?

    init(id: WorkspaceTab.ID, showing shown: TerminalShown, in store: ZuttoStore) {
        self.id = id
        self.store = store
        cover = shown.cover
        hasPicture = shown.hasPicture
        takesInput = shown.takesInput
        doubt = shown.doubtful
    }

    /// Sends a key as the program asked for it. `false`: refused, nothing was sent, nothing is kept for later. A
    /// page key that scrolled the terminal sent nothing either, and answers as any key: by whether the tab takes
    /// input.
    @discardableResult
    public func press(_ key: TerminalInput, with modifiers: KeyModifiers = []) -> Bool {
        if modifiers.isEmpty, key == .pageUp || key == .pageDown {
            return store?.tabs.page(key, in: id) ?? false
        }

        return store?.tabs.sendKey(to: id) { shell in
            shell.press(key, with: modifiers)
        } ?? false
    }

    /// Types text, as from a keyboard: "/", "~". `false`: refused, and nothing is kept.
    @discardableResult
    public func type(_ text: String) -> Bool {
        guard !text.isEmpty else {
            return true
        }

        return store?.tabs.sendKey(to: id) { shell in
            shell.type(text)
        } ?? false
    }

    /// Refuses what is typed from now on, on any keyboard, or takes it again: for a screen that is on its way to
    /// another tab, while this one is still in sight and has the keyboard. What is refused is counted in
    /// `refusedInputs`. A message goes on, and `takesInput` stays as it is, as nothing is wrong with the tab. It ends by
    /// itself when a surface comes into sight, or is handed another terminal.
    public func refuseKeys(_ refuses: Bool) {
        store?.tabs.refuseKeys(refuses, in: id)
    }

    /// Sends a longer text as one paste, then Return by itself, for a screen with a field of its own. `true`: it was
    /// handed over, and the field can be cleared. `false`: refused, nothing was sent. Should the connection go before
    /// the session prints anything after it, `Messages.inDoubt(in:)` has it; it is never sent again by itself.
    /// Modifiers that are held are let go and not applied: they are for a key, and the message's Return is none the
    /// person pressed.
    @discardableResult
    public func send(_ message: String, pressingReturn: Bool = true) -> Bool {
        guard !message.isEmpty || pressingReturn else {
            return true
        }

        // Return alone is a key.
        guard !message.isEmpty else {
            heldModifiers = []

            return press(.enter)
        }

        return handOver(message, pressingReturn: pressingReturn) { $0.handOver(message, in: id) }
    }

    /// Sends the message in the tab's field (`Messages.inField(of:)`), and takes it from there. One with files stays in
    /// the field until they are on the tab's machine and it was pasted, which `sending` says and which goes on by
    /// itself, whatever is on screen.
    ///
    /// `false`: refused, and the message stays as it is: there is none, it is on its way already, or the tab takes no
    /// input.
    ///
    /// The files go over the connection there is, and are kept there for a day in a folder only the account can read. Then
    /// Claude Code is pasted the path of each picture, one after the other with a moment between them, as it makes a
    /// picture of a path that is a paste of its own; then the paths of the other files with the text; and then Return. Any
    /// other program is pasted all of it at once, without Return.
    ///
    /// One without files is pasted with its Return.
    ///
    /// Where Claude Code was killed and only its status is left, nothing is pasted: the shell that has the tab back
    /// would get the words, and some run each line of a paste. The message stays in the field, and
    /// `Messages.outcome(in:)` says why (`SendingFailure.Kind.claudeCodeGone`).
    ///
    /// The tab has to stay open until it was pasted: one that was left meanwhile fails, and what the machine had of its
    /// files already is removed there.
    @discardableResult
    public func sendMessage() -> Bool {
        guard let owner, let message = owner.messages.inField(of: id), message.state == .written, !message.isEmpty else {
            return false
        }

        guard !owner.state.isClaudeCodeGone(from: id) else {
            owner.messages.refuse(SendingFailure(.claudeCodeGone), in: id)

            return false
        }

        guard !message.files.isEmpty else {
            let isSent = handOver(message.text, pressingReturn: true) { messages in
                messages.begin(message.id, in: id)

                return message.id
            }

            if isSent {
                owner.messages.sent(message.id)
            }

            return isSent
        }

        guard takesInput else {
            refusedInputs += 1

            return false
        }

        return owner.sender.send(message)
    }

    /// Pastes a text into the session as a message.
    ///
    /// - Parameter note: Notes it among the messages, once it is known that the tab takes it, and says its id.
    private func handOver(_ text: String, pressingReturn: Bool, noting note: (Messages) -> Message.ID) -> Bool {
        guard let store else {
            return false
        }

        return store.tabs.send(to: id) { session, shell in
            heldModifiers = []

            // The Return of a message is the message's, and no key of its own: it
            // has no moment apart from the message's.
            session.sending(note(store.messages)) {
                shell.paste(text)

                if pressingReturn {
                    shell.press(.enter, with: [])
                }
            }
        }
    }

    /// Attaches again now: a tab that could not attach or opens slowly connects anew, and one whose machine is not
    /// connected has its machine tried.
    public func tryAgain() {
        store?.send(.tab(.tryAgain(id)))
    }

    /// Takes the tab from the other Zutto that shows it. Only for the person's tap; the engine never does it by
    /// itself.
    public func showHere() {
        store?.send(.tab(.showHere(id)))
    }

    /// Asks the tab's machine to start its ended session again. The tab attaches once it runs. Under `.ended` over
    /// a session that its machine says runs, as when its shell ended and the machine has not said so yet, it
    /// attaches anew instead, as `tryAgain()` does; under any other cover of a tab that is there it does nothing. A
    /// start that the machine refuses, or that could not be asked, is a failed change (`ZuttoStore.failedChanges`),
    /// and the cover is `.ended` again.
    public func startAgain() {
        store?.send(.tab(.startAgain(id)))
    }

    // MARK: What the terminal's view says

    /// The view took the keyboard or lost it. Whoever takes or gives it while the surface is in sight changes the
    /// wish with it; a surface that leaves keeps the wish for when it is back.
    func took(focus: Bool, changingTheWish: Bool) {
        if hasFocus != focus {
            hasFocus = focus
        }

        if changingTheWish {
            wantsFocus = focus
        }
    }

    /// The person tapped the terminal, which has the keyboard.
    package func wasTapped() {
        taps += 1
    }

    /// A key used the held modifiers up.
    func heldWereUsed() {
        if !held.isEmpty {
            held = []
        }
    }
}
