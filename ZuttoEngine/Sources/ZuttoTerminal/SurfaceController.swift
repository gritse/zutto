//
//  SurfaceController.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import SwiftUI
internal import UIKit
internal import ZuttoEngine

/// The controller behind a `TerminalSurface`: it tells the engine when the surface
/// comes into sight and goes out of it, and hosts the terminal's view while it has
/// the terminal.
///
/// What UIKit says decides: the surface is in sight from when it did appear until it
/// did disappear. A sheet and a full-screen cover over it say nothing, so its tab
/// stays attached under them; a screen pushed on top, and a pop, say both.
final class SurfaceController: UIViewController {
    private(set) var terminal: TabTerminal
    private(set) var style: TerminalStyle

    /// The surface's number, by which the engine names it.
    private(set) var number = 0

    /// Whether UIKit said that the surface did appear, and not yet that it did
    /// disappear.
    private(set) var isInSight = false

    /// Whether SwiftUI took the surface away for good (`wasTakenAway`).
    private var isGone = false

    /// Whether UIKit said that the surface will disappear, and not yet that it did
    /// appear again or is gone: UIKit takes the keyboard from the view then, and
    /// gives it back when the surface comes back.
    private(set) var isLeaving = false

    /// Whether the phone is being turned, or the screen's size changes otherwise:
    /// from when UIKit says that it will until the change is over. It is one change
    /// of the terminal's size, and none of the sizes on the way is taken.
    private(set) var isTurning = false

    /// The size the surface had when its layout last stood still, what waits for it
    /// to stand still again, and since when it moves
    /// (`SurfaceController+Fitting.swift`).
    var stillSize: CGSize?
    var settling: Task<Void, Never>?
    var movingSince: ContinuousClock.Instant?

    /// What ends a turn whose end UIKit never says.
    private var turning: Task<Void, Never>?

    /// Whether the keyboard is on its way to the terminal by the engine's own hand,
    /// as when the surface comes back from another screen with it: UIKit brings it
    /// a moment later, once the one that went with the other screen is gone, and the
    /// size in between is none to tell a session. From when the engine gave it until
    /// UIKit says that a keyboard is shown, or `keyboardLimit` passed.
    private(set) var awaitsKeyboard = false

    /// What ends the wait for a keyboard of which UIKit never says that it is
    /// shown.
    private var awaitingKeyboard: Task<Void, Never>?

    /// Whether the terminal is owed the keyboard: a view that had it, or was to
    /// have it, was replaced while something presented over the surface had the
    /// keyboard, so UIKit has nothing to give it back to afterwards.
    var owesKeyboard = false

    /// What looks whether what was presented over the surface is gone, while the
    /// terminal is owed the keyboard: UIKit tells a screen nothing when a sheet over
    /// it goes, so no event ends the wait. It looks only while the debt stands, the
    /// surface is in sight and something covers it, and ends with any of the three.
    var settlingKeyboard: Task<Void, Never>?

    /// Whether the screen the surface is in hides it and keeps it in its place.
    var isHidden = false {
        didSet {
            if isInSight, isHidden != oldValue {
                terminal.hid(in: number, isHidden)
            }
        }
    }

    /// What keeps the terminal's picture as the surface goes, if anything does.
    var pictures: TerminalPictures?

    /// Told the size of the text that a pinch ended with; `nil`: nobody keeps one, and there is no pinch.
    var onTextSize: ((Int) -> Void)?

    /// The pinch that is under way (`SurfaceController+Pinching.swift`).
    var pinch: TextPinch?

    /// Whether the terminal is drawn larger from its end, and not from its top.
    var pinchesFromTheEnd = false

    /// What the pinch looked like at its end, over the terminal until that is drawn in its new font.
    var endOfPinch: UIView?

    let ticks = UISelectionFeedbackGenerator()

    /// How the app opens a link, as SwiftUI has it where the surface is.
    var openLink: (URL) -> Void = { _ in }

    init(terminal: TabTerminal, style: TerminalStyle) {
        self.terminal = terminal
        self.style = style

        super.init(nibName: nil, bundle: nil)

        number = Surfaces.add(self)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardWasShown),
            name: UIResponder.keyboardDidShowNotification,
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appIsBeingLeft),
            name: UIApplication.willResignActiveNotification,
            object: nil
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("not made from a file")
    }

    /// Whether the surface is in sight, not on its way out and under nothing that
    /// is presented over it: whoever takes the keyboard from its view then, or gives
    /// it, is the person or a text field of the same screen, and the wish goes with
    /// it. A sheet's field only borrows the keyboard.
    var isInSightAndUncovered: Bool {
        isInSight && !isLeaving && !isCovered
    }

    /// The terminal's views in the surface. One while nothing changes; asked of the
    /// view itself, as a view that moved to another surface is no longer here. One that
    /// is on its way out (`unhost`) is none any more: nobody takes the keyboard over from it.
    var hosted: [PhoneTerminalView] {
        viewIfLoaded?.subviews.compactMap { $0 as? PhoneTerminalView }.filter { !$0.isOnItsWayOut } ?? []
    }

    var isDark: Bool {
        traitCollection.userInterfaceStyle == .dark
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        layoutMoved()
    }

    /// A turn of the phone is one change of size: the views keep theirs from here
    /// until it is over, and take the one there is once it stands still.
    override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)

        isTurning = true
        layoutMoved()

        turning?.cancel()
        turning = Task { [weak self] in
            guard (try? await Task.sleep(for: Self.turnLimit)) != nil else {
                return
            }

            self?.turned()
        }

        let isAwaited = coordinator.animate(alongsideTransition: nil) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.turned()
            }
        }

        if !isAwaited {
            turned()
        }
    }

    private func turned() {
        turning?.cancel()
        turning = nil

        guard isTurning else {
            return
        }

        isTurning = false
        layoutMoved()
    }

    /// The engine gave the terminal the keyboard by itself: the sizes on the
    /// keyboard's way are held, like those of a turn.
    func awaitKeyboard() {
        awaitsKeyboard = true
        layoutMoved()

        awaitingKeyboard?.cancel()
        awaitingKeyboard = Task { [weak self] in
            guard (try? await Task.sleep(for: Self.keyboardLimit)) != nil else {
                return
            }

            self?.keyboardCame()
        }
    }

    /// The app may be ended from here on without another word.
    @objc private func appIsBeingLeft() {
        if isInSight {
            pictures?.take(of: terminal)
        }
    }

    @objc private func keyboardWasShown() {
        keyboardCame()
    }

    private func keyboardCame() {
        awaitingKeyboard?.cancel()
        awaitingKeyboard = nil

        guard awaitsKeyboard else {
            return
        }

        awaitsKeyboard = false
        layoutMoved()
    }

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = UIColor(isDark ? style.dark.background : style.light.background)
        view.clipsToBounds = true
        addPinch()

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: SurfaceController, _: UITraitCollection) in
            self.restyle()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        guard !isGone else {
            return
        }

        // UIKit says so a second time after a swipe back that was not finished,
        // with no word in between that the surface went: it attaches once.
        // A surface that did appear is neither on its way out nor being turned.
        isLeaving = false
        turned()
        layoutMoved()

        guard !isInSight else {
            return
        }

        isInSight = true
        terminal.appeared(in: number, shownBy: PhoneTerminals.shared, isHidden: isHidden)
    }

    /// Going away holds the size first: the bars that move with the screen would
    /// resize the program for a moment.
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        pictures?.take(of: terminal)
        isLeaving = true
        layoutMoved()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)

        wentAway()
    }

    /// The surface is gone: UIKit says nothing of one whose whole screen is taken away while it is
    /// on its way out, and it would have its tab's session again as soon as no other is in sight.
    /// Of one that was on its way in it says nothing either (iOS 27.2). If it did, that one would
    /// be in sight for good, as nothing would say that it went.
    func wasTakenAway() {
        isGone = true
        wentAway()
    }

    private func wentAway() {
        guard isInSight else {
            return
        }

        // One whose end UIKit never says must not keep the terminal from its size for good.
        endPinch(taking: false)

        isInSight = false
        owesKeyboard = false
        awaitsKeyboard = false
        awaitingKeyboard?.cancel()
        awaitingKeyboard = nil
        terminal.disappeared(from: number)
    }

    /// The same, with whether the screen hides it. The two can change at once, as at the
    /// end of a turn to another tab: nobody is to be taken to look at the tab that was
    /// left, or at one that comes hidden, for the moment between.
    func show(_ terminal: TabTerminal, style: TerminalStyle, isHidden: Bool) {
        if isHidden {
            self.isHidden = true
        }

        show(terminal, style: style)
        self.isHidden = isHidden
    }

    /// The same surface is handed a terminal, which may be another tab's, and a
    /// style.
    func show(_ terminal: TabTerminal, style: TerminalStyle) {
        if style != self.style {
            self.style = style
            restyle()
        }

        guard terminal !== self.terminal else {
            return
        }

        let old = self.terminal

        self.terminal = terminal

        guard isInSight else {
            return
        }

        // The keyboard stays with the surface: the other tab's terminal has it
        // once it is painted.
        if hosted.contains(where: \.isFirstResponder) {
            terminal.isFocused = true
        }

        // Another store's terminal: the surface went out of the first store's sight.
        if terminal.isOfTheSameStore(as: old) {
            terminal.took(over: number)
        } else {
            old.disappeared(from: number)
            terminal.appeared(in: number, shownBy: PhoneTerminals.shared, isHidden: isHidden)
        }
    }

    /// Puts a terminal's view into the surface, in place of the one it shows, with
    /// the keyboard if that one had it, and in the surface's style and appearance,
    /// which may have changed while the view waited for its paint.
    ///
    /// The view comes in the size it was made in, which its session was told. A
    /// surface that has another by now gives it that as after any movement, once it
    /// stood still: the keyboard a view takes over is on its way back just then,
    /// and a size taken at once would be one the session is told for a moment.
    func host(_ fresh: PhoneTerminalView) {
        let others = hosted.filter { $0 !== fresh }
        let hadKeyboard = others.contains(where: \.isFirstResponder)

        if fresh.superview !== view {
            view.addSubview(fresh)
        }

        fresh.tapBringsKeyboard = { [weak self] in
            self?.terminal.cover?.passesByItself ?? true
        }

        fresh.onTap = { [weak self] in
            self?.terminal.wasTapped()
        }

        // Another font gives the view another grid in the frame it has, and the frame
        // for it another again: the session hears of the last, at once, as a style
        // is no movement.
        fresh.changingItsSizeOnce {
            if fresh.apply(style, isDark: isDark), !holdsSizes {
                fit(fresh)
            }
        }

        layoutMoved()

        // Under a sheet the view that goes still counts as the one with the keyboard, which is away: the fresh one is
        // owed it, and took it over the sheet otherwise.
        if hadKeyboard {
            focus(fresh, true)
        }

        others.forEach { $0.removeFromSuperview() }
    }

    /// Takes a terminal's view out of the surface, if it is in it. One that has the keyboard is unseen at
    /// once and goes a moment later: this is called in the middle of SwiftUI's update of the screen
    /// (`updateUIViewController`), and UIKit has SwiftUI draw the same screen as the keyboard moves. An
    /// update within an update came to no end with some screens, and the app stood still.
    func unhost(_ old: PhoneTerminalView) {
        guard old.superview === viewIfLoaded else {
            return
        }

        guard old.isFirstResponder else {
            old.removeFromSuperview()

            return
        }

        old.isOnItsWayOut = true

        Task {
            // A field that came with the other tab has the keyboard by then, mostly, and it stays up.
            await Task.yield()
            old.removeFromSuperview()
        }
    }

    /// The terminal as it is on screen; `nil` while its tab has nothing there yet.
    func drawTerminal(scale: CGFloat) -> UIImage? {
        guard terminal.hasPicture, let shown = hosted.last, shown.window != nil, !shown.bounds.isEmpty else {
            return nil
        }

        let format = UIGraphicsImageRendererFormat()

        format.scale = scale
        format.opaque = true

        var isDrawn = false
        let area = CGRect(origin: .zero, size: shown.bounds.size)

        // Whole pixels: one that the terminal covers in part is dark, as a line at the edge.
        let whole = CGSize(width: (area.width * scale).rounded(.down) / scale, height: (area.height * scale).rounded(.down) / scale)

        let image = UIGraphicsImageRenderer(size: whole, format: format).image { _ in
            isDrawn = shown.drawHierarchy(in: area, afterScreenUpdates: false)
        }

        return isDrawn ? image : nil
    }

    func open(_ url: URL) {
        openLink(url)
    }

    private func restyle() {
        viewIfLoaded?.backgroundColor = UIColor(isDark ? style.dark.background : style.light.background)

        // Another font has cells of another size: the rows are fitted anew.
        for terminal in hosted {
            terminal.changingItsSizeOnce {
                if terminal.apply(style, isDark: isDark), !holdsSizes {
                    fit(terminal)
                }
            }
        }
    }
}

#endif
