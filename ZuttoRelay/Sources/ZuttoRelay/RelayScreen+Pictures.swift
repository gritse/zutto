//
//  RelayScreen+Pictures.swift
//  Zutto
//

import SwiftTerm

// The pictures programs sent with the kitty graphics protocol, for a window's terminal
// that attached. This terminal has stored them, and the paint leaves them out.
//
// They follow the paint in pieces, among what the shell prints, each once the window has
// shown most of what it was sent (`TerminalRelay+Pictures.swift`). So the text shows
// first, what the shell prints next waits behind one piece at most, and a window that
// went is sent nothing more. Only the screen that was painted has its pictures sent, and
// only those that placeholder cells show, or nothing does yet (`PictureQueue`): the cells
// are in the paint, and find their picture once it is there.
//
// A piece is sent where the window's terminal is between sequences and in the middle of
// no picture of a program's (`GraphicsWatch`), and a picture that was begun is given up
// before a command of a program's could be joined to it. It is begun again after that,
// and also after an erase of the screen, the app's Clear among them: a terminal drops an
// unfinished picture then, and this one keeps those in placeholder cells (SwiftTerm from
// `1.99.6-hangar.16`, as Ghostty).
//
// Lost is:
//
// - A picture this terminal had only a part of at the paint: a program sends it in many
//   commands, and the paint comes between two of them.
// - An animation that a program goes on with, by a frame or by starting it, before it
//   was sent: it is another picture then, and the window's terminal had none to change.
// - One that was given up so often, for commands of a program's, that what the window
//   takes is used up: it does not fit any more, and is left out for good.
// - Where only one of the two terminals is a SwiftTerm from `1.99.6-hangar.16` on, the
//   pictures that one of them drops at an erase and the other keeps. An older window has
//   blank cells then, until the program sends the pictures again: the released ones name
//   no `picture_bytes`, and no attach brings them any. An older session has none to bring
//   at the next attach, and until then the window goes on showing its own.
//
// And as long as a program's own picture is unfinished, the rest waits, also when the
// program broke it off, as one that was ended in the middle of sending: until the next
// graphics command, or, for a window that is SwiftTerm, the next erase of the screen.
// Neither may come while this window is attached.

nonisolated extension RelayScreen {
    /// A window's terminal that was painted just now is to get what this one has stored,
    /// if the window takes pictures.
    func queueThePictures() {
        guard pictureLimit > 0 else {
            pictures = nil

            return
        }

        pictures = PictureQueue(
            storedPictures(),
            shown: shownPictures(),
            isAlternateScreen: terminal.isCurrentBufferAlternate,
            limit: pictureLimit,
            putsInOrder: windowIsSwiftTerm
        )
        letGoOfTheQueueOnceItIsDone()
    }

    /// Whether the window's terminal can be sent a piece here.
    var canSendAPiece: Bool {
        guard hasWindow, let pictures, splitter.isBetweenSequences, !splitter.graphics.isPictureUnfinished else {
            return false
        }

        return pictures.hasMore(isAlternateScreen: terminal.isCurrentBufferAlternate)
    }

    /// The next piece, or nothing where none can be sent, no picture is left, or the next
    /// one is left out: `canSendAPiece` then says whether to ask again.
    func nextPiece() -> [UInt8] {
        guard canSendAPiece else {
            return []
        }

        defer {
            letGoOfTheQueueOnceItIsDone()
        }

        return pictures?.nextPiece(of: storedPictures(), isAlternateScreen: terminal.isCurrentBufferAlternate) ?? []
    }

    /// What ends the picture that is unfinished in the window's terminal, where that can
    /// be told it: nothing inside a sequence, or when no picture is.
    func giveUpTheBegunPicture() -> [UInt8] {
        guard hasWindow, splitter.isBetweenSequences else {
            return []
        }

        return pictures?.giveUpTheBegunPicture() ?? []
    }

    /// Before a read: the pictures still to be sent are as they are now, and a command
    /// of a program's is marked while one of them is unfinished.
    func lookAtThePictures() {
        splitter.marksApplicationCommands = pictures?.hasBegun ?? false
        splitter.erasedTheScreen = false

        if pictures != nil {
            pictures?.look(at: storedPictures(), isAlternateScreen: terminal.isCurrentBufferAlternate)
        }
    }

    /// After a read: those it took away or changed are not sent any more, and what an
    /// erase of the screen cut off is begun again.
    func dropThePicturesThatChanged() {
        if splitter.erasedTheScreen {
            pictures?.screenWasErased()
        }

        if pictures != nil {
            pictures?.followRead(storedPictures(), isAlternateScreen: terminal.isCurrentBufferAlternate)
            letGoOfTheQueueOnceItIsDone()
        }
    }

    /// A queue is followed through every read, which a window that has all it gets does
    /// not pay for.
    private func letGoOfTheQueueOnceItIsDone() {
        if pictures?.isDone == true {
            pictures = nil
        }
    }

    /// The IDs of the pictures that placeholder cells on the screen show. Each cell of the
    /// screen is looked at, once for a paint, which reads them all as well.
    private func shownPictures() -> Set<UInt32> {
        terminal.terminalLock.withLock {
            let snapshot = terminal.kittyGraphicsRenderSnapshot()

            // The size of a cell decides only which cells at a picture's edges stay blank, as
            // it is fitted into its cells: a usual one does.
            return Set(terminal.visibleKittyPlaceholderPlacements(snapshot: snapshot, cellWidth: 8, cellHeight: 16).map(\.imageId))
        }
    }

    private func storedPictures() -> KittyGraphicsRenderSnapshot {
        terminal.terminalLock.withLock {
            terminal.kittyGraphicsRenderSnapshot()
        }
    }
}
