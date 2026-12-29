//
//  PhoneShell.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import SwiftTerm
internal import UIKit
internal import ZuttoClient
internal import ZuttoEngine
internal import ZuttoProtocol

/// One attach's session with its view: the shared library's shell
/// (`SessionShell`), which stands between the session and the view, and what the
/// engine asks of the two. An attach has one view in its life: the next attach
/// has a fresh one, which takes this one's place once it is painted.
final class PhoneShell: TabShelling {
    var onPainted: () -> Void = {}
    var onLost: () -> Void = {}
    var onShellEnded: () -> Void = {}
    var onGrid: (TerminalGrid) -> Void = { _ in }
    var onFocus: (Bool, Bool) -> Void = { _, _ in }
    var onHeldUsed: () -> Void = {}

    private let session: TabSession
    private let shell: SessionShell<PhoneTerminalView>
    private let isAppActive: () -> Bool

    /// The attach's view, from when it was made.
    private var view: PhoneTerminalView?

    /// The surface the view is in, or was made for.
    private var surface: Int?

    /// Whether the session was let go of.
    private var isLetGo = false

    /// What waits for the app to be in front, to make the view then.
    private var activation: (any NSObjectProtocol)?
    private var resets: [any NSObjectProtocol] = []

    /// What is held for the next key, as it was asked for: what the view has less of was
    /// used up by one.
    private var wantsHeld: KeyModifiers = []

    /// Whether what is held is being set from here, and not used up by a key.
    private var isSettingHeld = false

    init(session: TabSession, isAppActive: @escaping () -> Bool) {
        self.session = session
        self.isAppActive = isAppActive

        // What the terminal says of a lost session in its own lines is the engine's
        // sentence. The phone starts no shell, so nothing says that one did not start.
        let wording = SessionWording { [session] _ in
            session.lossWords
        } shellNotStarted: { _ in
            ""
        }

        shell = SessionShell(terminal: nil, session: session, wording: wording)

        // The shell also hands a tab whose session is gone a view to say so in,
        // which is no paint.
        shell.onAttach = { [weak self] _, _ in
            guard let self, session.loss == nil else {
                return
            }

            // The paint may have ended in another grid than the view's bounds hold,
            // as another window told the session its size in between.
            view?.takeGridOfBounds()
            onPainted()
        }

        shell.onLoss = { [weak self] _ in
            self?.onLost()
        }

        shell.onExit = { [weak self] _ in
            self?.onShellEnded()
        }
    }

    isolated deinit {
        stopWaiting()
    }

    var held: KeyModifiers {
        get {
            view?.heldModifiers ?? wantsHeld
        }

        set {
            wantsHeld = newValue

            // The view says that `ctrl` and `option` were reset whoever turns them off:
            // only a key that used them up is told on.
            isSettingHeld = true
            view?.heldModifiers = newValue
            isSettingHeld = false
        }
    }

    /// Lets go of all that was held once a key used up any of it.
    private func letGoOfWhatWasUsed() {
        guard let view, !isSettingHeld, !view.isPuttingHeldAside, !view.isInAKey, view.heldModifiers != wantsHeld else {
            return
        }

        held = []
        onHeldUsed()
    }

    func attach(for surface: Int) {
        self.surface = surface

        guard isAppActive() else {
            activation = NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.attachNow()
                }
            }

            return
        }

        attachNow()
    }

    /// The one place a terminal view is made, and only while the app is in front.
    /// It is laid out off the screen in the whole rows its surface holds, and the
    /// session is told that size before it is asked for the paint: so the paint
    /// comes in this screen's size, and every program draws once.
    private func attachNow() {
        stopWaiting()

        guard !isLetGo, view == nil, isAppActive(), let surface, let controller = Surfaces.controller(of: surface) else {
            return
        }

        let fresh = PhoneTerminalView(size: controller.sizeForAFreshView, style: controller.style, isDark: controller.isDark)

        controller.fit(fresh)

        fresh.onAnswer = { [weak session] bytes in
            session?.answer(bytes)
        }

        fresh.onLink = { [weak controller] url in
            controller?.open(url)
        }

        fresh.heldModifiers = wantsHeld
        fresh.layoutIfNeeded()
        view = fresh

        fresh.onKey = { [weak self] in
            self?.letGoOfWhatWasUsed()
        }

        // A key that comes past the view's own ways for one, as Backspace of the
        // system's keyboard.
        resets = [Notification.Name.terminalViewControlModifierReset, .terminalViewMetaModifierReset].map { name in
            NotificationCenter.default.addObserver(forName: name, object: fresh, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.letGoOfWhatWasUsed()
                }
            }
        }

        // A surface that holds no terminal yet, as one laid out with no height, tells
        // no size: the paint comes in the size the session has, and the surface's
        // own is told once it has one.
        if fresh.holdsAGrid {
            session.resize(to: fresh.terminalSize)
        }

        shell.attach(fresh)
    }

    func place(in surface: Int) {
        guard let view, let controller = Surfaces.controller(of: surface) else {
            return
        }

        self.surface = surface

        view.onGrid = { [weak self] columns, rows in
            self?.onGrid(TerminalGrid(columns: columns, rows: rows))
        }

        view.onFocus = { [weak self] hasFocus in
            guard let self else {
                return
            }

            // A surface that leaves has the keyboard taken from it by UIKit, and so
            // has one that something is presented over: both keep the wish for when
            // they are back.
            let controller = self.surface.flatMap(Surfaces.controller)

            onFocus(hasFocus, controller?.isInSightAndUncovered == true)
        }

        session.isBehindSomething = { [weak view] in
            view?.isBehindAPresentedScreen == true
        }

        controller.host(view)

        let grid = view.terminalDimensions

        onGrid(TerminalGrid(columns: grid.cols, rows: grid.rows))
        onFocus(view.isFirstResponder, false)
    }

    func letGo() {
        isLetGo = true
        stopWaiting()
        shell.letGo()
    }

    func discard() {
        stopWaiting()

        resets.forEach(NotificationCenter.default.removeObserver)
        resets = []

        guard let view else {
            return
        }

        view.onGrid = { _, _ in }
        view.onFocus = { _ in }
        view.onKey = {}
        shell.stopReporting()

        if let surface {
            Surfaces.controller(of: surface)?.unhost(view)
        }

        self.view = nil
    }

    func press(_ key: TerminalInput, with modifiers: KeyModifiers) {
        view?.press(key, with: modifiers)
    }

    func type(_ text: String) {
        view?.type(text)
    }

    func paste(_ text: String) {
        view?.paste(text: text)
    }

    func focus(_ wanted: Bool) {
        guard let view, let surface else {
            return
        }

        Surfaces.controller(of: surface)?.focus(view, wanted)
    }

    func restoreFocus() {
        guard let view, let surface else {
            return
        }

        Surfaces.controller(of: surface)?.restoreFocus(to: view)
    }

    private func stopWaiting() {
        if let activation {
            NotificationCenter.default.removeObserver(activation)
        }

        activation = nil
    }
}

#endif
