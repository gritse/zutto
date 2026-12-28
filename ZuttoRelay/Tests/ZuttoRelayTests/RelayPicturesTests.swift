//
//  RelayPicturesTests.swift
//  ZuttoTests
//

import SwiftTerm
import Testing
@testable import ZuttoProtocol
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The pictures a window's terminal gets after its paint, piece by piece among what the
/// shell prints, on real SwiftTerm terminals: what a program sent earlier is there again
/// and looks the same, and nothing the program does meanwhile is spoilt by it.
///
/// Escape sequences are written with `\u{1B}` for `ESC`.
@MainActor
struct RelayPicturesTests {
    private nonisolated static let limit = WireHello.mostPictureBytes

    /// The start of a clipboard command too long to be kept back whole: the headless
    /// terminal is inside it once it read this.
    private static let longCommandStart = "\u{1B}]52;c;" + String(repeating: "QUJD", count: 200)

    /// The window's terminal, which reads the relay's outputs as they come.
    private final class Window {
        private(set) var terminal: ViewlessTerminal?

        /// Everything it sent back. No picture is to have it answer: that would be
        /// typed into the shell.
        private(set) var answered: [UInt8] = []

        func read(_ outputs: [RelayOutput]) {
            for output in outputs {
                switch output {
                case .painted(let paint):
                    terminal = .painted(with: paint)

                case .appPrinted(let bytes), .shellPrinted(let bytes, _):
                    answered += terminal?.feed(bytes) ?? []

                default:
                    break
                }
            }
        }
    }

    private func bytes(_ text: String) -> [UInt8] {
        Array(text.utf8)
    }

    /// A relay of a window that takes pictures, whose terminal was detached, and that
    /// read `printed` since.
    private func relay(printed: String, taking limit: Int = RelayPicturesTests.limit) async -> TerminalRelay {
        let relay = TerminalRelay()

        // The size of the terminals it is compared with.
        _ = await relay.take(.windowResized(TerminalSize(cols: 80, rows: 24, cellWidth: 0, cellHeight: 0)))
        _ = await relay.take(.windowTakesPictures(limit, isSwiftTerm: true))
        _ = await relay.take(.windowDetached)
        _ = await relay.take(.shellPrinted(bytes(printed)))

        return relay
    }

    /// Has the window read pieces until there is none, or as many as asked.
    ///
    /// - Returns: The pieces.
    @discardableResult
    private func sendPieces(_ most: Int = .max, of relay: TerminalRelay, to window: Window) async -> [[UInt8]] {
        var pieces: [[UInt8]] = []

        while pieces.count < most, await relay.hasMorePieces {
            let outputs = await relay.take(.windowHasRoom).outputs

            // Nothing for a picture that is left out: there may be more.
            guard case .shellPrinted(let piece, _)? = outputs.first else {
                continue
            }

            window.read(outputs)
            pieces.append(piece)
        }

        return pieces
    }

    /// The shell prints, and the window reads what it gets of it.
    private func print(_ text: String, on relay: TerminalRelay, to window: Window) async {
        window.read(await relay.take(.shellPrinted(bytes(text))).outputs)
    }

    /// A terminal that read all of it, to compare the window's with.
    private func whole(_ text: String) -> ViewlessTerminal {
        let terminal = ViewlessTerminal()

        terminal.feed(text)

        return terminal
    }

    // MARK: The same pictures

    /// The ways a cell names its picture: a color of the 256, a true color, and an
    /// underline color for the placement.
    @Test(arguments: [
        (42, "", "38;5;42"),
        (0x0A_0B0C, "", "38;2;10;11;12"),
        (0x0A_0B0C, ",p=7", "38;2;10;11;12;58;5;7"),
        (42, ",p=7,x=2,y=1,w=4,h=2,z=-5", "38;5;42;58;5;7"),
    ] as [(UInt32, String, String)])
    func pictureInPlaceholderCellsLooksTheSame(id: UInt32, more: String, color: String) async throws {
        let text = "before\r\n" + PlayedPicture.small(id) + PlayedPicture.placing(id, more: more) + PlayedPicture.cells(color: color) + "after"
        let relay = await relay(printed: text)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(of: relay, to: window)

        let terminal = try #require(window.terminal)
        let whole = whole(text)

        #expect(!whole.shownPictures.isEmpty)
        #expect(terminal.shownPictures == whole.shownPictures)
        #expect(terminal.pictures == whole.pictures)
        #expect(terminal.differences(from: whole) == [])
        #expect(window.answered.isEmpty)
    }

    /// The third mark of a cell: the picture's ID needs all four bytes.
    @Test func pictureWithAnIDOfFourBytesLooksTheSame() async throws {
        let id: UInt32 = 0x02_00002A
        let row = "\u{1B}[38;5;42m\u{10EEEE}\u{305}\u{305}\u{30E}\u{10EEEE}\u{305}\u{30D}\u{30E}\u{1B}[0m"
        let text = PlayedPicture.small(id) + PlayedPicture.placing(id) + row
        let relay = await relay(printed: text)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(of: relay, to: window)

        #expect(window.terminal?.shownPictures.count == 2)
        #expect(window.terminal?.shownPictures == whole(text).shownPictures)
    }

    /// Claude Code's case: a full-screen program shows a picture on its own screen,
    /// one that takes several pieces.
    @Test func pictureOnTheScreenOfAFullScreenProgramComesBack() async throws {
        let text = "$ claude\r\n\u{1B}[?1049h\u{1B}[H" + PlayedPicture.large(42).joined() + PlayedPicture.placing(42) + PlayedPicture.cells(color: "38;5;42")
        let relay = await relay(printed: text)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)

        #expect(window.terminal?.shownPictures.isEmpty == true)

        let pieces = await sendPieces(of: relay, to: window)
        let terminal = try #require(window.terminal)

        #expect(pieces.count == 5)
        #expect(terminal.terminal.isCurrentBufferAlternate)
        #expect(terminal.shownPictures == whole(text).shownPictures)
        #expect(!terminal.shownPictures.isEmpty)
        #expect(window.answered.isEmpty)
    }

    /// A program may store a picture now and show it later: the window's terminal has it.
    @Test func pictureThatIsNotPlacedYetCanBePlacedAfterThePaint() async {
        let relay = await relay(printed: PlayedPicture.small(42) + PlayedPicture.cells(color: "38;5;42"))
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(of: relay, to: window)
        await print(PlayedPicture.placing(42), on: relay, to: window)

        #expect(window.terminal?.shownPictures.isEmpty == false)
    }

    // MARK: Who gets them

    /// A window that names no number, as every app before this one, gets the same paint
    /// a window that takes pictures gets, and never a byte more, whatever is asked.
    @Test func windowThatTakesNoneGetsThePaintAlone() async throws {
        let text = "before\r\n" + PlayedPicture.small(42) + PlayedPicture.placing(42) + PlayedPicture.cells(color: "38;5;42")
        let plain = TerminalRelay()

        _ = await plain.take(.windowResized(TerminalSize(cols: 80, rows: 24, cellWidth: 0, cellHeight: 0)))
        _ = await plain.take(.windowDetached)
        _ = await plain.take(.shellPrinted(bytes(text)))

        let without = await plain.take(.windowAttached).outputs
        let with = await relay(printed: text).take(.windowAttached).outputs

        guard case .painted(let paint) = try #require(without.first) else {
            Issue.record("A paint was to come first")
            return
        }

        #expect(without.count == 1)
        #expect(with == without)
        #expect(!paint.steps.contains { String(decoding: $0.bytes, as: UTF8.self).contains("\u{1B}_G") })
        #expect(await plain.take(.windowHasRoom).outputs.isEmpty)
        #expect(await plain.take(.shellPrinted(bytes(PlayedPicture.small(1)))).outputs == [
            .shellPrinted(bytes(PlayedPicture.small(1)), read: PlayedPicture.small(1).utf8.count),
        ])
        #expect(await plain.take(.windowHasRoom).outputs.isEmpty)
    }

    /// The newest picture is larger than what the window takes, and the one before fits.
    @Test func windowIsSentNoMoreThanItTakes() async {
        let relay = await relay(printed: PlayedPicture.small(42) + PlayedPicture.large(9).joined(), taking: 100_000)
        let few = Window()
        let all = Window()

        few.read(await relay.take(.windowAttached).outputs)

        let small = await sendPieces(of: relay, to: few)

        _ = await relay.take(.windowTakesPictures(2 << 20, isSwiftTerm: true))
        all.read(await relay.take(.windowAttached).outputs)

        let both = await sendPieces(of: relay, to: all)

        #expect(small.reduce(0) { $0 + $1.count } < 1024)
        #expect(few.terminal?.pictures.keys.sorted() == [42])
        #expect(both.reduce(0) { $0 + $1.count } <= 2 << 20)
        #expect(all.terminal?.pictures.keys.sorted() == [9, 42])
    }

    /// A window that takes less than there is gets what is on its screen, as after a
    /// resize the picture Claude Code did not send again, and not the newer one that no
    /// cell shows any more.
    @Test func pictureOnTheScreenFindsRoomBeforeANewerOne() async {
        let printed = PlayedPicture.large(1).joined() + PlayedPicture.placing(1)
            + PlayedPicture.large(2, seed: 5).joined() + PlayedPicture.placing(2)
            + PlayedPicture.cells(color: "38;5;2") + "\u{1B}[2J\u{1B}[H" + PlayedPicture.cells(color: "38;5;1")
        let relay = await relay(printed: printed, taking: 200_000)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(of: relay, to: window)

        #expect(window.terminal?.pictures.keys.sorted() == [1])
        #expect(window.terminal?.shownPictures == whole(printed).shownPictures)
        #expect(window.terminal?.shownPictures.isEmpty == false)
    }

    // MARK: The program goes on meanwhile

    /// What the shell prints between two pieces reaches the window in its order, and the
    /// picture is whole all the same.
    @Test func outputBetweenPiecesComesInItsOrder() async throws {
        let before = PlayedPicture.large(1).joined() + PlayedPicture.placing(1) + PlayedPicture.cells(color: "38;5;1")
        let relay = await relay(printed: before)
        let window = Window()
        var printed = before

        window.read(await relay.take(.windowAttached).outputs)

        for line in 1...8 {
            let text = "line \(line) \u{1B}[3\(line % 8)m日本\u{1B}[0m\u{1B}]2;title \(line)\u{07}\r\n"

            await sendPieces(1, of: relay, to: window)
            await print(text, on: relay, to: window)
            printed += text
        }

        let terminal = try #require(window.terminal)
        let whole = whole(printed)

        #expect(terminal.pictures == whole.pictures)
        #expect(terminal.shownPictures == whole.shownPictures)
        #expect(terminal.fingerprint == whole.fingerprint)
        #expect(window.answered.isEmpty)
    }

    /// A read can end between a character and what joins it, and a piece then comes
    /// between the two: a terminal finds what is joined in the cell before the cursor,
    /// which no piece moves. A placeholder cell is such a character with its marks.
    @Test(arguments: [
        ("\u{1B}[38;5;1m\u{10EEEE}", "\u{305}\u{30D}\u{1B}[0m"),
        ("\u{1B}[38;5;1m\u{10EEEE}\u{305}", "\u{30D}\u{1B}[0m"),
        ("👍", "🏽 ok"),
        ("👩\u{200D}", "💻 ok"),
        ("👩", "\u{200D}💻 ok"),
        ("e", "\u{301}te"),
    ])
    func pieceBetweenTheHalvesOfACharacterLeavesItWhole(first: String, second: String) async throws {
        let before = PlayedPicture.large(1).joined() + PlayedPicture.placing(1) + "\u{1B}[2;1H"
        let relay = await relay(printed: before)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await print("text " + first, on: relay, to: window)

        #expect(await sendPieces(1, of: relay, to: window).count == 1)

        await print(second, on: relay, to: window)
        await sendPieces(of: relay, to: window)

        let terminal = try #require(window.terminal)
        let whole = whole(before + "text " + first + second)

        #expect(terminal.screen == whole.screen)
        #expect(terminal.shownPictures == whole.shownPictures)
    }

    /// Nothing is put into a sequence the shell is in the middle of printing.
    @Test func noPieceComesInsideASequence() async throws {
        let relay = await relay(printed: PlayedPicture.large(1).joined())
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(1, of: relay, to: window)
        await print("text" + Self.longCommandStart, on: relay, to: window)

        #expect(await sendPieces(of: relay, to: window).isEmpty)

        await print("REVG\u{07}after", on: relay, to: window)
        await sendPieces(of: relay, to: window)

        let terminal = try #require(window.terminal)

        #expect(terminal.pictures.keys.sorted() == [1])
        #expect(terminal.screen.contains("textafter"))
    }

    /// A picture of the program's comes while one of the session's is unfinished: each
    /// terminal ends up with both, the one that was there begun anew.
    @Test(arguments: [true, false])
    func pictureOfTheProgramsThatMeetsAnUnfinishedOneIsNotSpoilt(comesInASequence: Bool) async throws {
        let before = PlayedPicture.large(1).joined() + PlayedPicture.placing(1)
        let theirs = PlayedPicture.small(2, value: 7) + PlayedPicture.placing(2)
        let relay = await relay(printed: before)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(2, of: relay, to: window)

        // Inside a string of the program's nothing is said of the unfinished one: it
        // would end that string.
        if comesInASequence {
            await print(Self.longCommandStart, on: relay, to: window)
            await print("REVG\u{07}between" + theirs, on: relay, to: window)
        } else {
            await print("between" + theirs, on: relay, to: window)
        }

        let terminal = try #require(window.terminal)

        #expect(terminal.pictures.keys.sorted() == [2])

        await sendPieces(of: relay, to: window)

        #expect(terminal.pictures == whole(before + theirs).pictures)
        #expect(terminal.pictures.count == 2)
        #expect(terminal.screen.contains("between"))
        #expect(!terminal.screen.contains("REVG"))
        #expect(window.answered.isEmpty)
    }

    /// The reverse: between two commands of a picture of the program's no piece comes,
    /// however often there is room. Then the rest does.
    @Test func noPieceComesIntoAnUnfinishedPictureOfTheProgram() async throws {
        let before = PlayedPicture.small(1) + PlayedPicture.placing(1)
        let theirs = PlayedPicture.large(2, seed: 5)
        let relay = await relay(printed: before)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)

        for command in theirs.dropLast() {
            await print(command + "text", on: relay, to: window)

            #expect(await sendPieces(of: relay, to: window).isEmpty)
        }

        await print(theirs[theirs.count - 1], on: relay, to: window)
        await sendPieces(of: relay, to: window)

        #expect(window.terminal?.pictures == whole(before + theirs.joined()).pictures)
        #expect(window.terminal?.pictures.count == 2)
        #expect(window.answered.isEmpty)
    }

    /// Deleted or sent anew under its ID while it was unfinished here, or before it was
    /// begun: what was there does not come back.
    @Test(arguments: [0, 2, 5], ["\u{1B}_Ga=d,d=I,i=1,q=2\u{1B}\\", PlayedPicture.small(1, value: 3), "\u{1B}c"])
    func pictureThatTheProgramTookAwayDoesNotComeBack(piecesBefore: Int, change: String) async throws {
        let before = PlayedPicture.large(1).joined() + PlayedPicture.placing(1)
        let relay = await relay(printed: before)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(piecesBefore, of: relay, to: window)
        await print(change, on: relay, to: window)
        await sendPieces(of: relay, to: window)

        // The next picture is taken for itself.
        await print(PlayedPicture.small(8), on: relay, to: window)

        let terminal = try #require(window.terminal)

        #expect(terminal.pictures == whole(before + change + PlayedPicture.small(8)).pictures)
        #expect(terminal.pictures[8] != nil)
        #expect(window.answered.isEmpty)
    }

    /// The ways a screen is erased: alone, with the scrollback in both orders, and on a
    /// full-screen program's screen within one read.
    private nonisolated static let erases = [
        "\u{1B}[2J",
        "\u{1B}[H\u{1B}[2J\u{1B}[3J",
        "\u{1B}[3J\u{1B}[H\u{1B}[2J",
        "\u{1B}[?1049h\u{1B}[2J\u{1B}[?1049l",
    ]

    /// A program erases the screen and writes its cells again, without the picture, as
    /// Claude Code does after a resize: the picture is there, whether the erase came
    /// before it was begun, in the middle of it, or after it. One that is not placed goes
    /// with the erase of its screen.
    @Test(arguments: [0, 2, 4, 6], erases)
    func pictureInPlaceholderCellsOutlivesAnErase(piecesBefore: Int, erase: String) async throws {
        let before = PlayedPicture.large(1).joined() + PlayedPicture.placing(1) + PlayedPicture.cells(color: "38;5;1") + PlayedPicture.small(2)
        let after = erase + "\u{1B}[H" + PlayedPicture.cells(color: "38;5;1") + "after"
        let relay = await relay(printed: before)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(piecesBefore, of: relay, to: window)
        await print(after, on: relay, to: window)
        await sendPieces(of: relay, to: window)

        let whole = whole(before + after)
        let terminal = try #require(window.terminal)

        #expect(terminal.pictures == whole.pictures)
        #expect(terminal.pictures[1] != nil)
        #expect(terminal.shownPictures == whole.shownPictures)
        #expect(!terminal.shownPictures.isEmpty)
        #expect(window.answered.isEmpty)
    }

    /// A program is ended in the middle of a picture of its own, and the next one erases
    /// the screen: ours, which waited for the rest of that one, come then.
    @Test func eraseEndsTheWaitForAPictureThatWasBrokenOff() async throws {
        let before = PlayedPicture.large(1).joined() + PlayedPicture.placing(1)
        let brokenOff = PlayedPicture.large(2, seed: 5).prefix(3).joined()
        let relay = await relay(printed: before)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await print(brokenOff + "$ ", on: relay, to: window)

        #expect(await sendPieces(of: relay, to: window).isEmpty)

        await print("\u{1B}[H\u{1B}[2J", on: relay, to: window)
        await sendPieces(of: relay, to: window)

        let terminal = try #require(window.terminal)

        #expect(terminal.pictures == whole(before + brokenOff + "\u{1B}[2J").pictures)
        #expect(terminal.pictures.keys.sorted() == [1])
        #expect(window.answered.isEmpty)
    }

    /// A program that erases the screen again and again, each time in the middle of the
    /// same picture, uses up what the window takes. That comes to an end: the picture is
    /// left out, the one behind it comes, and so does the program's next one.
    @Test func erasesUseUpWhatTheWindowTakesAndNoMore() async throws {
        let before = PlayedPicture.small(2) + PlayedPicture.placing(2) + PlayedPicture.large(1).joined() + PlayedPicture.placing(1)
        let limit = 400_000
        let relay = await relay(printed: before, taking: limit)
        let window = Window()
        var sent = 0
        var erases = 0

        window.read(await relay.take(.windowAttached).outputs)

        while await relay.hasMorePieces, erases < 100 {
            let pieces = await sendPieces(2, of: relay, to: window)

            // What ends a picture is no part of one, and is not counted.
            sent += pieces.filter { $0 != PictureSequences.givingUp(1) }.reduce(0) { $0 + $1.count }
            erases += 1

            await print("\u{1B}[H\u{1B}[2J", on: relay, to: window)
        }

        let terminal = try #require(window.terminal)

        #expect((3..<100).contains(erases))
        #expect(sent <= limit)
        #expect(terminal.pictures.keys.sorted() == [2])

        await print(PlayedPicture.small(8) + PlayedPicture.placing(8), on: relay, to: window)

        #expect(terminal.pictures.keys.sorted() == [2, 8])
        #expect(window.answered.isEmpty)
    }

    /// The app's Clear, which is not the shell's output, does the same: a picture in
    /// placeholder cells stays, whether or not it was begun, and one that is not placed
    /// goes and does not come back.
    @Test(arguments: [0, 1, 3, 6])
    func appsClearLeavesPicturesInPlaceholderCells(piecesBefore: Int) async throws {
        let before = PlayedPicture.large(1).joined() + PlayedPicture.placing(1) + PlayedPicture.small(2)
        let clear = "\u{1B}[2J\u{1B}[3J\u{1B}[H"
        let relay = await relay(printed: before)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)

        // The small one is the newest, and a piece of its own.
        await sendPieces(piecesBefore, of: relay, to: window)
        window.read(await relay.take(.appPrinted(bytes(clear))).outputs)
        await sendPieces(of: relay, to: window)
        await print(PlayedPicture.small(8), on: relay, to: window)

        let terminal = try #require(window.terminal)

        #expect(terminal.pictures == whole(before + clear + PlayedPicture.small(8)).pictures)
        #expect(terminal.pictures.keys.sorted() == [1, 8])
        #expect(window.answered.isEmpty)
    }

    /// A terminal that is full lets go of the picture that was used the longest ago. The
    /// window's got the newest first, and has to let go of the same one all the same:
    /// after the attach alone, after the program showed an old one again, and with one it
    /// stored while they were on their way.
    @Test(arguments: ["", PlayedPicture.placing(1, more: ",p=9")], ["", PlayedPicture.small(20)])
    func windowThatIsFullLetsGoOfTheSamePictures(shownAgain: String, storedMeanwhile: String) async throws {
        let before = (1...5).map { PlayedPicture.huge($0) }.joined()
        let relay = await relay(printed: before)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(2, of: relay, to: window)
        await print(storedMeanwhile, on: relay, to: window)
        await sendPieces(of: relay, to: window)

        let whole = whole(before + storedMeanwhile)
        let terminal = try #require(window.terminal)

        #expect(terminal.pictures == whole.pictures)

        for text in [shownAgain, PlayedPicture.huge(6), PlayedPicture.huge(7)] {
            await print(text, on: relay, to: window)
            whole.feed(text)

            #expect(terminal.pictures.keys.sorted() == whole.pictures.keys.sorted())
        }

        #expect(terminal.pictures[7] != nil)
        #expect(window.answered.isEmpty)
    }

    /// Putting the pictures in order changes nothing that is shown, at any moment, and
    /// keeps a placement the program made at a position meanwhile.
    @Test func orderOfThePicturesChangesNothingThatIsShown() async throws {
        let before = PlayedPicture.small(1) + PlayedPicture.placing(1) + PlayedPicture.small(2) + PlayedPicture.placing(2)
            + PlayedPicture.cells(color: "38;5;1") + PlayedPicture.cells(color: "38;5;2")
        let relay = await relay(printed: before)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(2, of: relay, to: window)
        await print("\u{1B}_Ga=p,q=2,i=1,c=2,r=1\u{1B}\\", on: relay, to: window)

        let terminal = try #require(window.terminal)
        // Its `storageGeneration` rises with every change of a picture or a placement.
        let shown = terminal.terminal.kittyGraphicsRenderSnapshot()
        let last = await sendPieces(of: relay, to: Window())

        #expect(last.count == 1)

        for byte in last.joined() {
            terminal.feed([byte])

            #expect(terminal.terminal.kittyGraphicsRenderSnapshot().storageGeneration == shown.storageGeneration)
        }

        #expect(shown.placements.contains { !$0.isVirtual })
    }

    /// Once the window has everything, reads are not followed for it any more.
    @Test func queueIsLetGoOfOnceTheWindowHasEverything() {
        for printed in ["text", PlayedPicture.small(1), PlayedPicture.small(1) + PlayedPicture.small(2)] {
            let screen = RelayScreen()

            screen.pictureLimit = Self.limit
            screen.windowIsSwiftTerm = true
            _ = screen.detach()
            _ = screen.read(bytes(printed)[...])
            _ = screen.attach()

            #expect((screen.pictures == nil) == (printed == "text"))

            while screen.canSendAPiece {
                _ = screen.nextPiece()
            }

            #expect(screen.pictures == nil)
        }
    }

    /// The same when the program took away what was left.
    @Test func queueIsLetGoOfOnceTheProgramTookThePicturesAway() {
        let screen = RelayScreen()

        screen.pictureLimit = Self.limit
        _ = screen.detach()
        _ = screen.read(bytes(PlayedPicture.small(1))[...])
        _ = screen.attach()
        _ = screen.read(bytes("\u{1B}[2J")[...])

        #expect(screen.pictures == nil)
    }

    /// The program that was there leaves its screen, or one takes the screen: what was
    /// unfinished is stored on neither the wrong screen nor in vain.
    @Test func switchOfScreenLeavesNoPictureOnTheWrongOne() async throws {
        let before = PlayedPicture.large(1).joined() + PlayedPicture.placing(1)
        let relay = await relay(printed: before)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(2, of: relay, to: window)
        await print("\u{1B}[?1049h", on: relay, to: window)
        await sendPieces(of: relay, to: window)

        let terminal = try #require(window.terminal)

        #expect(terminal.pictures.isEmpty)

        // A picture of the program's own there, which nothing is joined to.
        await print(PlayedPicture.small(5), on: relay, to: window)
        await sendPieces(of: relay, to: window)

        #expect(terminal.pictures.keys.sorted() == [5])

        await print("\u{1B}[?1049l", on: relay, to: window)
        await sendPieces(of: relay, to: window)

        #expect(terminal.pictures == whole(before).pictures)
        #expect(terminal.pictures.keys.sorted() == [1])
        #expect(window.answered.isEmpty)
    }

    @Test func picturesOfAProgramThatLeftAreNotSentToTheShellsScreen() async throws {
        let relay = await relay(printed: "\u{1B}[?1049h" + PlayedPicture.large(1).joined())
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(2, of: relay, to: window)
        await print("\u{1B}[?1049l" + PlayedPicture.small(2), on: relay, to: window)
        await sendPieces(of: relay, to: window)

        #expect(window.terminal?.pictures.keys.sorted() == [2])
    }

    // MARK: The window's terminal comes and goes

    /// Nothing is left to send for a window that went, or whose terminal did.
    @Test(arguments: [RelayInput.windowDetached, .windowDisconnected])
    func nothingIsSentOnceTheWindowIsGone(gone: RelayInput) async {
        let relay = await relay(printed: PlayedPicture.large(1).joined())
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(1, of: relay, to: window)

        #expect(await relay.take(gone).outputs == [.detached])
        #expect(await relay.take(.windowHasRoom).outputs.isEmpty)
        #expect(await relay.take(.shellPrinted(bytes("text"))).outputs == [.shellPrinted([], read: 4)])
        #expect(await relay.take(.windowHasRoom).outputs.isEmpty)
    }

    /// A second attach at once: the terminal that is shown until then has its unfinished
    /// picture ended, and the fresh one gets all of them from the start.
    @Test func secondAttachGetsThePicturesFromTheStart() async throws {
        let before = PlayedPicture.small(1) + PlayedPicture.large(2).joined()
        let relay = await relay(printed: before)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(2, of: relay, to: window)

        let shown = try #require(window.terminal)
        let again = await relay.take(.windowAttached).outputs

        #expect(again.count == 2)

        window.read(again)
        shown.feed(PlayedPicture.small(7))

        #expect(shown.pictures.keys.sorted() == [7])

        await sendPieces(of: relay, to: window)

        #expect(window.terminal !== shown)
        #expect(window.terminal?.pictures == whole(before).pictures)
    }

    /// Two attaches that waited get a paint each and the pictures once. A picture that
    /// came after the place where the wait ended, in the same read, is in the output
    /// alone, and one it replaced there does not come at all.
    @Test func picturesAreThoseOfThePaintsPlace() async throws {
        let relay = await relay(printed: PlayedPicture.small(1) + PlayedPicture.small(3) + Self.longCommandStart)
        let window = Window()

        _ = await relay.take(.windowAttached)
        _ = await relay.take(.windowAttached)

        let ended = await relay.take(.shellPrinted(bytes("\u{1B}\\" + PlayedPicture.small(2) + PlayedPicture.small(3, value: 9)))).outputs

        window.read(ended)

        let pieces = await sendPieces(of: relay, to: window)

        // The picture, and then the order of all three.
        #expect(ended.count == 3)
        #expect(pieces.count == 2)
        #expect(pieces.first.map { String(decoding: $0, as: UTF8.self).contains("a=t,q=2,i=1,") } == true)
        #expect(window.terminal?.pictures == whole(PlayedPicture.small(1) + PlayedPicture.small(2) + PlayedPicture.small(3, value: 9)).pictures)
    }

    /// A program sends a large picture in many commands, and the paint can come between
    /// two of them. That one picture is lost. The rest of it, one command or several,
    /// does nothing, and the next picture is stored as ever, as are those from before.
    @Test(arguments: [1, 3])
    func pictureThatIsStillArrivingIsLostAndNoOther(commandsAfter: Int) async throws {
        let theirs = PlayedPicture.large(5)
        let relay = await relay(printed: PlayedPicture.large(42, seed: 2).joined() + theirs.dropLast(commandsAfter).joined())
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)
        await sendPieces(2, of: relay, to: window)

        for command in theirs.suffix(commandsAfter) {
            await print(command, on: relay, to: window)
            await sendPieces(1, of: relay, to: window)
        }

        await print(PlayedPicture.small(43) + "after", on: relay, to: window)
        await sendPieces(of: relay, to: window)

        let terminal = try #require(window.terminal)

        #expect(terminal.pictures.keys.sorted() == [42, 43])
        #expect(terminal.screen.contains("after"))
        #expect(window.answered.isEmpty)
    }

    // MARK: How much at once

    /// A relay that runs, with a window that gives nothing back: it is sent no more than
    /// may be unshown, and the rest as it gives back. What the shell prints counts too,
    /// and goes first.
    @Test func windowIsSentTheNextPieceOnlyOnceItHasShownMostOfWhatItHas() async {
        let printed = PlayedPicture.large(1).joined() + PlayedPicture.large(2).joined()
        let pictures = await sizeOfAllPieces(printed: printed)
        let relay = await relay(printed: printed)
        let inbox = RelayInbox()
        let outputs = Collected<RelayOutput>()

        let relaying = Task {
            await relay.run(inbox) { _ in } emit: { outputs.add($0) }
        }

        func sent() -> Int {
            TerminalRelay.bytes(in: outputs.all)
        }

        inbox.put(.windowAttached)

        await waitUntil { sent() > TerminalRelay.mostUnshown - PictureQueue.pieceSize }
        try? await Task.sleep(for: .milliseconds(100))

        let first = sent()

        #expect(first <= TerminalRelay.mostUnshown)

        // The pieces are shown, and what the shell printed since is not: no room.
        inbox.shellPrinted(bytes(String(repeating: "x", count: 40_000)))
        inbox.giveBack(first)

        await waitUntil { sent() == first + 40_000 }
        try? await Task.sleep(for: .milliseconds(100))

        #expect(sent() == first + 40_000)

        // The window shows what it has, over and over.
        var shown = first

        await waitUntil(timeout: .seconds(20)) {
            let now = sent()

            #expect(now - shown <= TerminalRelay.mostUnshown)

            if now > shown {
                inbox.giveBack(now - shown)
                shown = now
            }

            return shown == pictures + 40_000
        }

        inbox.close()
        await relaying.value

        let window = Window()

        window.read(outputs.all)

        #expect(shown == pictures + 40_000)
        #expect(inbox.isShown(downTo: 0))
        #expect(window.terminal?.pictures.keys.sorted() == [1, 2])
        #expect(window.terminal?.screen.contains("xxx") == true)
    }

    private func sizeOfAllPieces(printed: String) async -> Int {
        let relay = await relay(printed: printed)
        let window = Window()

        window.read(await relay.take(.windowAttached).outputs)

        return await sendPieces(of: relay, to: window).reduce(0) { $0 + $1.count }
    }
}

private extension TerminalRelay {
    /// Whether another piece can be sent now.
    var hasMorePieces: Bool {
        screen.canSendAPiece
    }
}
