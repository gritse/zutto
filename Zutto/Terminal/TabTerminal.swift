//
//  TabTerminal.swift
//  Zutto
//

import SwiftTerm

/// The terminal view of a tab, whichever way its shell runs: what the app adds to
/// SwiftTerm's view. The window, the tab's session and the key monitor work with this,
/// and do not ask which view it is.
protocol TabTerminal: TerminalView {
    /// The settings the view is styled with. Setting other ones restyles it.
    var config: Config? { get set }

    /// Called when a key is pressed in the terminal that types something. A key with
    /// Command is a menu command, and is not reported.
    var keyPressed: () -> Void { get set }

    /// Whether a key typed in the terminal is refused, with a beep: its tab waits for
    /// its Mac (`TabRelayPhase.reconnecting`). A key with Command is a menu command,
    /// and goes through. A drop is refused then, too (`dropOperation(for:)`).
    var refusesTyping: Bool { get }

    /// Called when Return is pressed in the terminal: a command may have been entered.
    var returnPressed: () -> Void { get set }

    /// Called when the view takes the keyboard, by a click or because it was given it:
    /// in a split, its pane is focused.
    var keyboardTaken: () -> Void { get set }

    /// Asked when the view lands in a window: whether it takes the keyboard then. Only
    /// the focused pane does, so that the other panes of a split, which land beside
    /// it, leave the keyboard where it is.
    var takesKeyboardOnArrival: () -> Bool { get set }

    /// Called with the images a paste or a drop would send to the tab's machine, and
    /// what it came from, in place of pasting them or handing the key on
    /// (`sendPastedImages(from:for:)`).
    /// `nil` in a tab on this Mac, and with `remote-image-paste = false`: no paste
    /// sends any then.
    var imagesPasted: ((ImagePasteTrigger, ImagePasteOrigin) -> Void)? { get set }

    /// Called when a program asks to read or write the clipboard through OSC 52. The
    /// view reads, writes and answers nothing itself: the window decides, and types
    /// a read's reply into the tab. `nil` drops what is asked.
    var clipboardAsked: ((ClipboardAsk) -> Void)? { get set }

    /// The picture that the pane's context menu, while it is open, was opened on.
    var clickedPicture: ClickedPicture { get }
}
