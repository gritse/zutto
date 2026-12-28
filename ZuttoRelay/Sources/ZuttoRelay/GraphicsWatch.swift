//
//  GraphicsWatch.swift
//  Zutto
//

/// What the shell's output says of the pictures a program sends with the kitty graphics
/// protocol, followed by the splitter: whether one of them is unfinished in a terminal
/// that read everything handed on.
///
/// A large picture comes in many commands, each but the last with `m=1`, and a terminal
/// joins the next graphics command to it, whatever that one says. So nothing of the
/// session's own may stand between two of them, and no command of a program's may meet
/// a picture the session has begun (`PictureQueue`). SwiftTerm does not say whether a
/// picture is unfinished.
///
/// A terminal ends such a command at the bytes the splitter ends it at
/// (`RelaySplitter+Strings.swift`), and what it says is before its first `;`.
nonisolated struct GraphicsWatch {
    /// The longest text before a `;` that is read. Longer ones say nothing here.
    private static let longestControl = 512

    /// Whether the last graphics command left its picture unfinished.
    private(set) var isPictureUnfinished = false

    /// Whether the terminal drops an unfinished picture when the screen is erased, as
    /// SwiftTerm does. Others, as Ghostty and kitty, join the next command to it all the
    /// same.
    var dropsAtAnErase = false

    /// What the application command that is arriving said so far, until its first `;`.
    private var control: [UInt8]?

    /// Whether that `;` came.
    private var isControlWhole = false

    /// An application command, `ESC _`, started. Whether it is a graphics command its
    /// next byte says.
    mutating func commandStarted() {
        control = []
        isControlWhole = false
    }

    /// The command that started goes on with this.
    mutating func commandGoesOn(with text: ArraySlice<UInt8>) {
        guard let arrived = control, !isControlWhole else {
            return
        }

        let more = text.prefix { $0 != UInt8(ascii: ";") }

        control = arrived + more.prefix(Self.longestControl - arrived.count)
        isControlWhole = more.count < text.count
    }

    /// The command ended, with or without a `;` in it. A terminal carries it out only
    /// now.
    mutating func commandEnded() {
        guard let said = control else {
            return
        }

        control = nil

        // A terminal passes over control characters in a command.
        let words = said.filter { $0 >= 0x20 }

        guard words.first == UInt8(ascii: "G") else {
            return
        }

        isPictureUnfinished = Self.leavesAPictureUnfinished(words.dropFirst())
    }

    /// The command was cancelled, by `CAN` or `SUB`: it is as if it had not come.
    mutating func commandDropped() {
        control = nil
    }

    /// The screen was erased (`RelaySplitter.erasedTheScreen`).
    mutating func screenWasErased() {
        if dropsAtAnErase {
            isPictureUnfinished = false
        }
    }

    /// From here on another terminal reads what is handed on, which has read nothing of
    /// what a program began before.
    mutating func anotherTerminalReads() {
        isPictureUnfinished = false
        control = nil
    }

    /// Whether more of a picture follows a graphics command: it says `m=1`, and sends
    /// the picture itself and not the name of a file (`t`). What else it does counts for
    /// nothing: one that ends what was unfinished says no `m=1`, or begins something new.
    /// One with a blank in it a terminal refuses, and drops what was unfinished.
    private static func leavesAPictureUnfinished(_ control: ArraySlice<UInt8>) -> Bool {
        guard !control.contains(UInt8(ascii: " ")) else {
            return false
        }

        var saysMore = false

        for word in control.split(separator: UInt8(ascii: ",")) {
            let text = String(decoding: word, as: UTF8.self)

            if text.hasPrefix("m=") {
                saysMore = (Int(text.dropFirst(2)) ?? 0) > 0
            } else if text.hasPrefix("t="), text != "t=d" {
                return false
            }
        }

        return saysMore
    }
}
