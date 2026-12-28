//
//  PreviewTerminalTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
@testable import ZuttoEngine

/// A made-up terminal says what it was asked to say when it is made, with no surface
/// at all, and stays so; in a surface it is painted, and what covers it over a
/// picture comes again behind the paint; and its buttons do what they do for real.
///
/// One at a time: a made-up store's handlers settle over many turns of the main
/// actor, and many of them at once would keep it from the tests that wait by the
/// system's time.
@MainActor
@Suite(.serialized)
struct PreviewTerminalTests {
    /// What can lie over a terminal, each with and without a picture under it
    /// where that can be.
    private nonisolated static let covers: [(TerminalCover?, Bool)] = [
        (nil, true),
        (.opening(isSlow: false), false),
        (.opening(isSlow: true), false),
        (.reconnecting(nil), true),
        (.reconnecting(nil), false),
        (.reconnecting(Trouble(.noAnswer, isTriedAgain: true)), true),
        (.reconnecting(Trouble(.loginRefused)), false),
        (.shownElsewhere, true),
        (.shownElsewhere, false),
        (.ended(.shellEnded), true),
        (.ended(.lost), false),
        (.gone, false),
        (.failed(TerminalFailure(.notStarted)), false),
        (.failed(TerminalFailure(.noAnswer)), false),
        (.failed(TerminalFailure(.olderVersion)), true),
        (.failed(TerminalFailure(.thisAppTooOld)), true),
    ]

    /// The cover without what only the engine says of a trouble.
    private static func word(_ cover: TerminalCover?) -> String {
        switch cover {
        case .reconnecting(let trouble?): "reconnecting \(trouble.kind)"
        case .failed(let failure): "failed \(failure.kind)"
        default: "\(String(describing: cover))"
        }
    }

    /// The store behind a made-up terminal.
    private static func store(of terminal: TabTerminal) throws -> ZuttoStore {
        try #require(terminal.kept)
    }

    @Test(arguments: 0..<covers.count)
    func aTerminalSaysWhatItWasAskedToSayAndStaysSo(_ index: Int) async throws {
        let (cover, hasPicture) = Self.covers[index]
        let terminal = TabTerminal.preview(.shell, cover: cover, hasPicture: hasPicture)
        let store = try Self.store(of: terminal)

        #expect(Self.word(terminal.cover) == Self.word(cover))
        #expect(terminal.hasPicture == hasPicture, "\(Self.word(cover))")
        #expect(terminal.takesInput == (cover == nil))
        #expect(terminal.doubtfulInput == nil)

        // The handlers meet the played machine and session, and come to the same.
        await store.director?.settle()
        store.director?.pass(.seconds(2))
        await store.director?.settle()

        #expect(Self.word(terminal.cover) == Self.word(cover), "after the handlers settled")
        #expect(terminal.hasPicture == hasPicture, "\(Self.word(cover)), after the handlers settled")
        #expect(store.disagreements == [], "\(Self.word(cover))")
    }

    @Test
    func aTerminalIsMadeWithWhatWasTypedInDoubtAndWithControlHeld() async throws {
        let doubtful = TabTerminal.preview(messageInDoubt: "run the tests")

        #expect(doubtful.messageInDoubt?.text == "run the tests")
        #expect(doubtful.cover == nil)

        doubtful.messageInDoubt = nil

        #expect(doubtful.messageInDoubt == nil)

        let held = TabTerminal.preview(.shell, holdsControl: true)

        #expect(held.holdsControl)

        let doubted = TabTerminal.preview(isConnectionInDoubt: true)

        #expect(doubted.cover == nil)
        #expect(!doubted.takesInput)
        #expect(!doubted.type("x"))
        #expect(doubted.refusedInputs == 1)

        let store = try Self.store(of: doubted)

        await store.director?.settle()

        #expect(doubted.cover == nil)
        #expect(!doubted.takesInput)
    }

    /// The made-up machine keeps a file as a real one does, whatever its size, and the message
    /// is pasted: once every one of them failed as "the connection was lost".
    @Test(arguments: [0, 5, 200_000])
    func aMessageWithAFileIsSentToAMadeUpMachine(bytes: Int) async throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

        defer { try? FileManager.default.removeItem(at: file) }

        let terminal = TabTerminal.preview(.shell)

        for _ in 0..<20 {
            try Data(repeating: 7, count: bytes).write(to: file)
            terminal.owner?.messages.write("look", with: [MessageAttachment(file: file, name: "a.png")], in: terminal.id)

            #expect(terminal.sendMessage())
            #expect(await ZuttoEngineTests.eventually { terminal.sending?.isUnderWay == false })
            #expect(terminal.sending == .sent(pressedReturn: false))
        }
    }

    /// A surface, as the terminal's library has one: it says that it appeared, and
    /// a played view says that each attach painted it.
    private final class Surface {
        let number = 7
        let terminals = FakeTerminals()
        private var painted: Set<Int> = []
        private var lost: Set<Int> = []

        /// Has every attach's shell that was asked to attach and has not said so
        /// say that it was painted, and one whose session is gone say that, as
        /// the library's shell does, which reads the session.
        func paint() {
            for shell in terminals.shells {
                let attach = shell.session.number

                if shell.session.loss != nil, !lost.contains(attach) {
                    lost.insert(attach)
                    shell.onLost()
                } else if shell.session.loss == nil, !painted.contains(attach), shell.calls.contains(.attach(surface: number)) {
                    painted.insert(attach)
                    shell.onPainted()
                }
            }
        }
    }

    /// Waits until something holds, painting what the surface is asked to show.
    private func eventually(painting surface: Surface, _ holds: () -> Bool) async -> Bool {
        await ZuttoEngineTests.eventually(within: .seconds(5)) {
            surface.paint()

            return holds()
        }
    }

    @Test(arguments: 0..<covers.count)
    func inASurfaceItIsPaintedAndCoveredAgain(_ index: Int) async throws {
        let (cover, hasPicture) = Self.covers[index]
        let terminal = TabTerminal.preview(.claudeCode, cover: cover, hasPicture: hasPicture)
        let store = try Self.store(of: terminal)
        let surface = Surface()

        terminal.appeared(in: surface.number, shownBy: surface.terminals)

        // What covers it is there again, over a picture the surface's own view
        // painted where there is one.
        #expect(await eventually(painting: surface) {
            store.showing.heldTerminal == nil && Self.word(terminal.cover) == Self.word(cover) && terminal.hasPicture == hasPicture
                && (!hasPicture || surface.terminals.shells.contains { $0.calls.contains(.place(surface: surface.number)) })
        }, "\(Self.word(cover)): it is \(Self.word(terminal.cover)), with a picture: \(terminal.hasPicture)")

        await store.director?.settle()

        #expect(Self.word(terminal.cover) == Self.word(cover))
        #expect(store.state.tab.surfaces.map(\.id) == [surface.number])
    }

    /// What a preview of a cover shows as it is first drawn: from the moment a
    /// surface shows the terminal, what it says of itself never changes, though the
    /// tab attaches, is painted and is covered again behind it.
    @Test(arguments: 0..<covers.count)
    func inItsFirstSurfaceACoverDoesNotBlink(_ index: Int) async throws {
        let (cover, hasPicture) = Self.covers[index]
        let terminal = TabTerminal.preview(.shell, cover: cover, hasPicture: hasPicture)
        let store = try Self.store(of: terminal)
        let surface = Surface()
        var seen: Set<String> = []

        store.afterSend = {
            seen.insert("\(Self.word(terminal.cover)), picture \(terminal.hasPicture), input \(terminal.takesInput)")
        }

        terminal.appeared(in: surface.number, shownBy: surface.terminals)

        #expect(await eventually(painting: surface) { store.showing.heldTerminal == nil })

        await store.director?.settle()
        surface.paint()
        await store.director?.settle()

        #expect(seen == ["\(Self.word(cover)), picture \(hasPicture), input \(cover == nil)"], "\(Self.word(cover))")
    }

    @Test
    func aTabAnotherZuttoShowsIsTakenBack() async throws {
        let terminal = TabTerminal.preview(cover: .shownElsewhere)
        let store = try Self.store(of: terminal)
        let surface = Surface()

        terminal.appeared(in: surface.number, shownBy: surface.terminals)

        #expect(await eventually(painting: surface) { store.showing.heldTerminal == nil && terminal.cover == .shownElsewhere && terminal.hasPicture })

        terminal.showHere()

        #expect(await eventually(painting: surface) { terminal.cover == nil && terminal.takesInput })
    }

    @Test
    func anEndedTabIsStartedAgain() async throws {
        let terminal = TabTerminal.preview(.shell, cover: .ended(.lost), hasPicture: false)
        let surface = Surface()

        terminal.appeared(in: surface.number, shownBy: surface.terminals)

        #expect(terminal.cover == .ended(.lost))

        terminal.startAgain()

        #expect(await eventually(painting: surface) { terminal.cover == nil })
    }

    @Test
    func aTerminalThatOpensSlowlyTurnsSlowWhenTimePasses() async throws {
        let terminal = TabTerminal.preview(cover: .opening(isSlow: false))
        let store = try Self.store(of: terminal)

        await store.director?.settle()

        #expect(terminal.cover == .opening(isSlow: false))

        store.director?.pass(.seconds(16))

        #expect(await ZuttoEngineTests.eventually { terminal.cover == .opening(isSlow: true) })
    }

    /// A made-up terminal holds the store it is of: once it was shown and nobody
    /// holds it any more, both go, with everything that was played for them.
    @Test(arguments: [TerminalCover?.none, .shownElsewhere, .reconnecting(Trouble(.noAnswer))])
    func aTerminalThatWasShownGoesAway(under cover: TerminalCover?) async throws {
        weak var terminal: TabTerminal?
        weak var store: ZuttoStore?
        weak var world: PlayedWorld?

        func look() async throws {
            let shown = TabTerminal.preview(.shell, cover: cover)
            let owner = try Self.store(of: shown)
            let surface = Surface()

            terminal = shown
            store = owner
            world = owner.director?.world

            shown.appeared(in: surface.number, shownBy: surface.terminals)

            #expect(await eventually(painting: surface) {
                owner.showing.heldTerminal == nil && Self.word(shown.cover) == Self.word(cover) && shown.hasPicture
            })

            await owner.director?.settle()
            shown.disappeared(from: surface.number)
        }

        try await look()

        #expect(await ZuttoEngineTests.eventually { terminal == nil }, "\(Self.word(cover)): the terminal is still there")
        #expect(await ZuttoEngineTests.eventually { store == nil }, "\(Self.word(cover)): its store is still there")
        #expect(await ZuttoEngineTests.eventually { world == nil }, "\(Self.word(cover)): what played it is still there")
    }

    /// A terminal that is only looked at does no work, as a store: an hour passes
    /// with nothing asked, said or painted.
    @Test(arguments: [TerminalCover?.none, .shownElsewhere])
    func anAttachedTerminalThatIsOnlyLookedAtDoesNoWork(under cover: TerminalCover?) async throws {
        let terminal = TabTerminal.preview(.claudeCode, cover: cover)
        let store = try Self.store(of: terminal)
        let director = try #require(store.director)
        let world = director.world
        let surface = Surface()

        terminal.appeared(in: surface.number, shownBy: surface.terminals)

        #expect(await eventually(painting: surface) {
            store.showing.heldTerminal == nil && terminal.cover == cover && terminal.hasPicture
        })

        await director.settle()

        // What the first minutes hold, as a link that nobody rides any more.
        director.pass(.seconds(300))
        await director.settle()

        let asked = world.ssh.asked
        let waits = world.timing.waits
        let activity = world.activity
        let calls = surface.terminals.shells.map(\.calls.count)

        for _ in 0..<12 {
            director.pass(.seconds(300))
            await director.settle()
        }

        #expect(world.ssh.asked == asked)
        #expect(world.timing.waits == waits, "waits were begun in an hour of nothing, of \(Set(world.timing.begun.dropFirst(waits)))")
        #expect(world.activity == activity)
        #expect(surface.terminals.shells.map(\.calls.count) == calls)
        #expect(terminal.cover == cover)
        #expect(terminal.takesInput == (cover == nil))
    }

    /// The recorded screens are drawn for the grid they are asked for: no row is
    /// wider than it, there are no more rows than it has, and what is typed shows.
    @Test(arguments: [PreviewScreen.shell, .claudeCode], [(80, 24), (47, 30), (20, 6), (2, 1), (120, 50)])
    func aScreenIsDrawnForItsGrid(_ kind: PreviewScreen, grid: (cols: Int, rows: Int)) {
        var screen = PlayedScreen(kind)

        screen.type(ArraySlice("echo hello".utf8))

        let drawn = String(decoding: screen.drawn(cols: grid.cols, rows: grid.rows), as: UTF8.self)

        // Every row is placed by its number, from the first column.
        let rows = drawn.components(separatedBy: "\u{1B}[").compactMap { piece -> (row: Int, text: String)? in
            guard let end = piece.firstIndex(of: "H"), piece[..<end].hasSuffix(";1"), let row = Int(piece[..<end].dropLast(2)) else {
                return nil
            }

            return (row, String(piece[piece.index(after: end)...]))
        }

        #expect(!rows.isEmpty)
        #expect(rows.allSatisfy { (1...grid.rows).contains($0.row) }, "\(kind) in \(grid)")

        if grid.cols >= 80, grid.rows >= 6 {
            #expect(drawn.contains("echo hello"))
        }
    }
}
