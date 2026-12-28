//
//  TerminalRelay+Pictures.swift
//  Zutto
//

// When a piece of the pictures goes to the window (`RelayScreen+Pictures.swift`).
//
// Nothing between the session and a window on another machine says how slow the way is:
// what carries the connection there reads as fast as the session writes, and keeps it.
// The window alone says so, by giving back what it has shown, as it does for everything
// the shell printed. So a piece goes out as what the shell printed does, is counted with
// it, and is sent only while little of all that is unshown. What the shell prints so
// always goes first, and waits behind `mostUnshown` bytes of pictures at most.

extension TerminalRelay {
    /// How many bytes are unshown at most once a piece was sent. On a line of 100 kB a
    /// second that is two thirds of a second.
    nonisolated static let mostUnshown = 64 << 10

    /// How many may be unshown for a piece to be sent.
    private nonisolated static let mostUnshownBefore = mostUnshown - PictureQueue.pieceSize

    /// Has the inbox say when the window has room for a piece, while there is one that
    /// can be sent. It is asked once at a time.
    func askForRoom(_ inbox: RelayInbox) {
        guard !asksForRoom, screen.canSendAPiece else {
            return
        }

        asksForRoom = true
        inbox.tellWhenShown(downTo: Self.mostUnshownBefore)
    }

    /// The inbox said that there is room. The shell may have printed since.
    ///
    /// - Returns: Whether there is still room.
    func thereIsStillRoom(in inbox: RelayInbox) -> Bool {
        asksForRoom = false

        return inbox.isShown(downTo: Self.mostUnshownBefore)
    }

    /// How many bytes these outputs have for the window to show and give back.
    nonisolated static func bytes(in outputs: [RelayOutput]) -> Int {
        outputs.reduce(0) { sum, output in
            guard case .shellPrinted(let bytes, _) = output else {
                return sum
            }

            return sum + bytes.count
        }
    }
}
