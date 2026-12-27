//
//  TerminalShowing.swift
//  ZuttoEngine
//

/// What shows the sessions of the open tab: the terminal's library, which has the
/// views, or a fake. The engine says "a shell for this session, a fresh view of it
/// for that surface, put it there, let it go", and knows no view.
package protocol TerminalShowing: AnyObject {
    /// What stands between one attach's session and its view.
    func shell(for session: TabSession) -> any TabShelling
}

/// One attach's session with its view, as the engine asks it.
///
/// A view is made in one place, for a surface, and only while the app is in front:
/// one made while the app counts as in the background would be handed to a
/// terminal that never draws.
package protocol TabShelling: AnyObject {
    /// Called when the session painted the fresh view, which took over.
    var onPainted: () -> Void { get set }

    /// Called when the session is gone without having been let go of.
    var onLost: () -> Void { get set }

    /// Called when the session's shell ended by itself.
    var onShellEnded: () -> Void { get set }

    /// Called with the columns and rows of the view on screen, whenever they change.
    var onGrid: (TerminalGrid) -> Void { get set }

    /// Called when the view took the keyboard or lost it, with whether that is the
    /// person's doing or a surface's that leaves, which keeps the wish.
    var onFocus: (_ hasFocus: Bool, _ changesTheWish: Bool) -> Void { get set }

    /// Called when a key used up what was held for it.
    var onHeldUsed: () -> Void { get set }

    /// Makes a fresh view in the size of the surface, off the screen, tells the
    /// session that size, and has the session paint it: so the paint comes in this
    /// screen's size, and every program draws once.
    func attach(for surface: Int)

    /// Puts the painted view into the surface, in place of whatever the surface
    /// shows, with the keyboard if what it replaces had it.
    func place(in surface: Int)

    /// Lets go of the session, which is told `close` and runs on. The view stays
    /// where it is, as the last picture, and takes nothing typed.
    func letGo()

    /// Takes the view off the screen for good.
    func discard()

    /// Sends a key through the view, which encodes it as the program asked.
    func press(_ key: TerminalInput, with modifiers: KeyModifiers)

    /// Types text through the view, as from a keyboard.
    func type(_ text: String)

    /// Pastes text through the view as one paste, bracketed when the program asked.
    /// What the paste sends has reached the session, as one write, before this
    /// returns: a key that is pressed after it arrives after it.
    func paste(_ text: String)

    /// The modifiers held for the next key, whichever keyboard it comes from.
    var held: KeyModifiers { get set }

    /// Gives the view the keyboard, or takes it away, on the person's or a screen's
    /// word: it is taken from whatever has it.
    func focus(_ wanted: Bool)

    /// Gives the view the keyboard that its tab's terminal is to have, as a view that
    /// took another's place or moved: by the engine itself, so only if nothing else
    /// on the screen has it. A text field that took it meanwhile keeps it, and the
    /// wish went with it.
    func restoreFocus()
}

extension TabShelling {
    /// `ctrl` alone among what is held.
    package var holdsControl: Bool {
        get {
            held.contains(.control)
        }

        set {
            held = newValue ? held.union(.control) : held.subtracting(.control)
        }
    }
}
