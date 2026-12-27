//
//  PhoneShellTests.swift
//  ZuttoTerminalTests
//

#if os(iOS)

import Foundation
import Testing
import UIKit
@testable import ZuttoClient
@testable import ZuttoEngine
@testable import ZuttoProtocol
@testable import ZuttoTerminal

/// One attach's shell with the real view, in the Simulator, on a played session: the
/// size before the paint, the one place a view is made, keys as the program asked for
/// them, what the terminal answers by itself, and one change of size when a movement
/// ends.
@MainActor
@Suite(.serialized)
struct PhoneShellTests {
    private let played = PlayedShell()

    private var client: FakeTabClient {
        played.client
    }

    private var session: TabSession {
        played.session
    }

    private var controller: SurfaceController {
        played.controller
    }

    private var presence: PlayedShell.Presence {
        played.presence
    }

    private var shell: any TabShelling {
        played.shell
    }

    private var sizes: [TerminalSize] {
        played.sizes
    }

    private func eventually(within limit: Duration = .seconds(5), _ holds: () -> Bool) async -> Bool {
        await played.eventually(within: limit, holds)
    }

    private func painted(_ bytes: String = "") async throws {
        try await played.painted(bytes)
    }

    /// The session is told the size of the surface before it is asked for its paint.
    @Test func theSizeComesBeforeThePaint() throws {
        shell.attach(for: controller.number)

        #expect(client.calls.count == 3)

        guard case .resize(let size) = try #require(client.calls.first) else {
            Issue.record("the first thing the session was told is \(String(describing: client.calls.first))")

            return
        }

        // The system's monospaced font at 13 points in 390 by 600 points.
        #expect(size.cols > 40 && size.cols < 60)
        #expect(size.rows > 30 && size.rows < 45)
        #expect(size.cellWidth > 0 && size.cellHeight > 0)
        #expect(client.calls.dropFirst() == [.restyle, .attach])
        #expect(controller.view.subviews.isEmpty)
    }

    /// A paint that ended in another grid, as another window told the session its
    /// size in between: the view takes the grid of its own bounds again, and the
    /// session is told it.
    @Test func aPaintInAnotherSizeIsFollowedByTheViewsOwnGrid() async throws {
        var grids: [TerminalGrid] = []

        shell.onGrid = { grids.append($0) }
        shell.attach(for: controller.number)

        let own = try #require(sizes.first)

        client.emit(.painted(RelayPaint(
            steps: [RelayPaintStep(cols: 30, rows: 10, bytes: Array("hello".utf8))],
            programStatus: [],
            isShowingAlternateScreen: false
        )))

        #expect(await eventually { sizes.count == 2 })
        #expect(sizes.last?.cols == own.cols)
        #expect(sizes.last?.rows == own.rows)

        shell.place(in: controller.number)

        #expect(grids.last == TerminalGrid(columns: own.cols, rows: own.rows))
    }

    /// No view is made while the app is not in front: the attach waits for it.
    @Test func noViewIsMadeWhileTheAppIsNotInFront() async {
        presence.isActive = false
        shell.attach(for: controller.number)

        #expect(client.calls.isEmpty)

        presence.isActive = true
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)

        #expect(await eventually { client.calls.last == .attach })
        #expect(sizes.count == 1)
    }

    @Test func anAttachThatWasLetGoOfMakesNoViewLater() async {
        presence.isActive = false
        shell.attach(for: controller.number)
        shell.letGo()

        presence.isActive = true
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        try? await Task.sleep(for: .milliseconds(100))

        #expect(client.calls == [.close])
    }

    /// One attach tells its size once, before the paint: the view comes in that
    /// size, so nothing is to tell when it is put on screen, then or a moment later.
    @Test func anAttachTellsItsSizeOnce() async throws {
        try await painted("hello")
        try? await Task.sleep(for: .milliseconds(500))

        #expect(sizes.count == 1)
        #expect(client.calls.prefix(3) == [.resize(try #require(sizes.first)), .restyle, .attach])
        #expect(!client.calls.dropFirst(3).contains { if case .resize = $0 { true } else { false } })
    }

    @Test func aPaintedViewIsPutIntoItsSurface() async throws {
        var grids: [TerminalGrid] = []

        shell.onGrid = { grids.append($0) }

        try await painted("hello")

        #expect(controller.view.subviews.count == 1)
        #expect(controller.view.subviews.first?.frame.width == controller.view.bounds.width)

        let size = try #require(sizes.first)

        #expect(grids.first == TerminalGrid(columns: size.cols, rows: size.rows))

        shell.discard()

        #expect(controller.view.subviews.isEmpty)
    }

    /// Keys go through the view, which knows what the program asked for.
    @Test func keysAreEncodedAsTheProgramAskedForThem() async throws {
        try await painted()

        shell.press(.up, with: [])
        shell.press(.escape, with: [])
        shell.press(.tab, with: [])
        shell.press(.tab, with: .shift)
        shell.press(.enter, with: [])
        shell.press(.backspace, with: [])
        shell.press(.character("c"), with: .control)
        shell.press(.character("x"), with: .option)
        shell.press(.left, with: .control)
        shell.type("~/")

        let plain = "\u{1B}[A" + "\u{1B}" + "\t" + "\u{1B}[Z" + "\r" + "\u{7F}" + "\u{03}" + "\u{1B}x" + "\u{1B}[1;5D" + "~/"

        #expect(await eventually { client.written == plain })

        // An editor asks for the cursor keys of an application: the same key is another sequence.
        client.emit(.shellPrinted(Array("\u{1B}[?1h".utf8), read: 5))
        #expect(await eventually { client.calls.contains(.giveBack(5)) })

        shell.press(.up, with: [])
        shell.press(.home, with: [])

        #expect(await eventually { client.written == plain + "\u{1B}OA" + "\u{1B}OH" })
    }

    @Test func ctrlIsHeldForOneKeyWhicheverWayItComes() async throws {
        var used = 0

        shell.onHeldUsed = { used += 1 }

        try await painted()

        shell.holdsControl = true
        #expect(shell.holdsControl)

        shell.type("d")

        #expect(await eventually { client.written == "\u{04}" })
        #expect(!shell.holdsControl)
        #expect(used == 1)

        shell.type("d")
        #expect(await eventually { client.written == "\u{04}d" })

        // A key that types nothing uses it up too.
        shell.holdsControl = true
        shell.press(.up, with: [])

        #expect(await eventually { client.written == "\u{04}d\u{1B}[1;5A" })
        #expect(!shell.holdsControl)
        #expect(used == 2)
    }

    /// `option` is the escape before a character, and `shift` a capital letter; a Return of
    /// the system's keyboard with `shift` is another key to a program that asked.
    @Test func optionAndShiftAreHeldForOneKeyAsCtrlIs() async throws {
        var used = 0

        shell.onHeldUsed = { used += 1 }

        try await painted()

        shell.held = .option
        shell.type("b")
        #expect(await eventually { client.written == "\u{1B}b" })
        #expect(shell.held.isEmpty)

        shell.held = .shift
        shell.type("b")
        #expect(await eventually { client.written == "\u{1B}bB" })
        #expect(shell.held.isEmpty)

        shell.held = .shift
        shell.press(.tab, with: [])
        #expect(await eventually { client.written == "\u{1B}bB\u{1B}[Z" })
        #expect(shell.held.isEmpty)
        #expect(used == 3)

        // Nothing is left for the key after.
        shell.type("b")
        #expect(await eventually { client.written == "\u{1B}bB\u{1B}[Zb" })
        #expect(used == 3)
    }

    /// The phone's keyboard says a letter and not a key.
    @Test func ctrlWithACyrillicLetterIsTheKeyInItsPlace() async throws {
        try await painted()

        shell.held = .control
        shell.type("с")
        #expect(await eventually { client.written == "\u{03}" })

        // As the keyboard begins a line.
        shell.held = .control
        shell.type("В")
        #expect(await eventually { client.written == "\u{03}\u{04}" })

        shell.held = .option
        shell.type("и")
        #expect(await eventually { client.written == "\u{03}\u{04}\u{1B}b" })

        // Alone it is the letter.
        shell.type("с")
        #expect(await eventually { client.written == "\u{03}\u{04}\u{1B}bс" })
    }

    /// All that is held counts for one key, and all of it goes with that key.
    @Test func whatIsHeldTogetherCountsTogetherAndGoesTogether() async throws {
        var used = 0

        shell.onHeldUsed = { used += 1 }

        try await painted()

        shell.held = [.control, .option, .shift]
        shell.press(.up, with: [])

        #expect(await eventually { client.written == "\u{1B}[1;8A" })
        #expect(shell.held.isEmpty)
        #expect(used == 1)

        // A letter takes `ctrl` alone outside the Kitty protocol, and leaves nothing held.
        shell.held = [.control, .option]
        shell.type("c")

        #expect(await eventually { client.written == "\u{1B}[1;8A\u{03}" })
        #expect(shell.held.isEmpty)
        #expect(used == 2)
    }

    /// A message is no key. The engine lets `ctrl` go before it hands a message
    /// over (`TabTerminal.send`): the view then writes the paste and a plain Return,
    /// and says of no key that it used `ctrl` up, though SwiftTerm's view says "reset"
    /// whoever turns it off. Left held, the Return would be the key that takes it.
    @Test func aMessageAfterCtrlWasLetGoIsAPasteAndAPlainReturn() async throws {
        var used = 0

        shell.onHeldUsed = { used += 1 }

        try await painted()

        shell.holdsControl = true
        shell.holdsControl = false
        shell.paste("git status")
        shell.press(.enter, with: [])

        #expect(client.calls.suffix(2) == [.write(Array("git status".utf8)), .write([13])])
        #expect(used == 0)
        #expect(!shell.holdsControl)

        // What the engine prevents: a Return under a held `ctrl` uses it up.
        shell.holdsControl = true
        shell.press(.enter, with: [])

        #expect(await eventually { used == 1 })
        #expect(!shell.holdsControl)
    }

    /// A message is one paste, in brackets when the program asked for them.
    @Test func aPasteIsBracketedWhenTheProgramAsked() async throws {
        try await painted("\u{1B}[?2004h")

        shell.paste("one two")
        shell.press(.enter, with: [])

        // Two writes, the paste whole and then Return, at once: nothing waits a turn.
        #expect(client.calls.suffix(2) == [.write(Array("\u{1B}[200~one two\u{1B}[201~".utf8)), .write([13])])
        #expect(session.unconfirmed == .keys)
    }

    /// A paste is the person's, as a key is: refused, it is counted and nothing of
    /// it is written, then or later.
    @Test func aPasteThatIsRefusedIsCountedAndWritesNothing() async throws {
        var refused = 0

        session.onRefused = { refused += 1 }

        try await painted("\u{1B}[?2004h")

        session.takesInput = false
        shell.paste("one two")
        shell.press(.enter, with: [])

        #expect(refused == 2)

        session.takesInput = true
        try? await Task.sleep(for: .milliseconds(200))

        #expect(client.written.isEmpty)
    }

    /// The same tab in a second surface, and back: the view moves, and each surface
    /// has it while it is the one in sight.
    @Test func aViewThatMovesToASecondSurfaceComesBack() async throws {
        let second = SurfaceController(terminal: ZuttoStore.live.terminal(for: PlayedShell.tab), style: .standard)

        second.loadViewIfNeeded()
        second.view.frame = CGRect(x: 0, y: 0, width: 390, height: 600)

        try await painted("hello")

        #expect(controller.view.subviews.count == 1)

        shell.place(in: second.number)

        #expect(controller.view.subviews.isEmpty)
        #expect(second.view.subviews.count == 1)

        shell.place(in: controller.number)

        #expect(controller.view.subviews.count == 1)
        #expect(second.view.subviews.isEmpty)

        shell.place(in: second.number)
        shell.place(in: controller.number)

        #expect(controller.view.subviews.count == 1)
    }

    @Test func aPasteIsPlainOtherwise() async throws {
        try await painted()

        shell.paste("one two")

        #expect(client.written == "one two")
    }

    /// What the terminal answers a program by itself is sent while the attach takes
    /// input, dropped otherwise, and is never a refused key.
    @Test func whatTheTerminalAnswersByItselfIsNoTyping() async throws {
        var refused = 0

        session.onRefused = { refused += 1 }

        try await painted()

        // A program asks what the terminal is.
        client.emit(.shellPrinted(Array("\u{1B}[c".utf8), read: 3))

        #expect(await eventually { client.written.hasPrefix("\u{1B}[?") })
        #expect(session.unconfirmed == nil)

        let answered = client.written

        session.takesInput = false
        client.emit(.shellPrinted(Array("\u{1B}[c".utf8), read: 3))
        try? await Task.sleep(for: .milliseconds(200))

        #expect(client.written == answered)
        #expect(refused == 0)

        // A key is refused and counted then.
        shell.type("x")

        #expect(await eventually { refused == 1 })
        #expect(client.written == answered)
    }

    /// A rotation moves the view's edges through several sizes: the session is told
    /// one. A surface on its way out tells none, and the one it has when it is back.
    @Test func oneChangeOfSizeIsToldWhenTheMovementEnds() async throws {
        try await painted()
        try? await Task.sleep(for: .milliseconds(400))

        let before = sizes.count

        for height in [560, 480, 400, 330] {
            controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: CGFloat(height))
            controller.view.layoutIfNeeded()
            try? await Task.sleep(for: .milliseconds(20))
        }

        #expect(await eventually { sizes.count == before + 1 })
        try? await Task.sleep(for: .milliseconds(400))
        #expect(sizes.count == before + 1)

        let settled = try #require(sizes.last)
        let first = try #require(sizes.first)

        #expect(settled.cols == first.cols)
        #expect(settled.rows < first.rows)

        // On its way out the bars move, and the program is not resized for it.
        controller.viewWillDisappear(false)
        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 250)
        controller.view.layoutIfNeeded()
        try? await Task.sleep(for: .milliseconds(400))

        #expect(sizes.count == before + 1)

        controller.view.frame = CGRect(x: 0, y: 0, width: 390, height: 330)
        controller.view.layoutIfNeeded()
        controller.viewDidAppear(false)
        try? await Task.sleep(for: .milliseconds(400))

        #expect(sizes.count == before + 1)
    }
}

#endif
