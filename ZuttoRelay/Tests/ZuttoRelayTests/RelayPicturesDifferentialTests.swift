//
//  RelayPicturesDifferentialTests.swift
//  ZuttoTests
//

import SwiftTerm
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// A window's terminal that gets the pictures from before its paint in pieces, against
/// the headless terminal that has them.
///
/// A program's output, made up at random of text and of pictures it stores, shows,
/// replaces and deletes, on both screens, is read cut at random places. At two of them a
/// window's terminal attaches. After it, a piece is sent wherever there is said to be
/// room, which is at random too, and that is asked anywhere: whether one can be sent there
/// is for the screen to say. The program erases its screen, with the scrollback or without,
/// at random and now and then right while a picture of the session's is unfinished. In the end the window's terminal has the pictures the
/// headless one has, but for those that are documented as lost
/// (`RelayScreen+Pictures.swift`), none that one has not, and the same text; and it
/// answered nothing.
///
/// The programs are the same in every run: each is made from its number.
///
/// Escape sequences are written with `\u{1B}` for `ESC` and `\u{07}` for `BEL`.
@Suite(.serialized)
struct RelayPicturesDifferentialTests {
    /// SplitMix64: the same numbers for the same seed, on every machine.
    private struct Numbers: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15

            var mixed = state

            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB

            return mixed ^ (mixed >> 31)
        }
    }

    /// Text a program prints, also between two commands of one picture.
    private static let texts: [String] = [
        "hello ", "日本 ", "👍 ", "Übersicht ", "cafe\u{301} ", "\r\n", "\u{1B}[31m", "\u{1B}[0m", "\u{1B}[3;4H", "\u{1B}[K",
        "\u{1B}]2;title\u{07}",
        "\u{1B}]52;c;" + String(repeating: "QUJD", count: 300) + "\u{07}",
        "\u{1B}]52;c;" + String(repeating: "QUJD", count: 300) + "\u{1B}\\",
    ]

    /// The ways a program erases its screen.
    private static let erases = ["\u{1B}[2J", "\u{1B}[H\u{1B}[2J\u{1B}[3J", "\u{1B}[3J\u{1B}[H\u{1B}[2J", "\u{1B}[3J"]

    /// A program's output, and where in it each picture is stored, from its first byte to
    /// its last. No two pictures have the same pixels.
    private struct Program {
        var output: [UInt8] = []
        var stored: [(pixels: [UInt8], from: Int, to: Int)] = []

        mutating func print(_ text: String) {
            output += text.utf8
        }

        mutating func store(_ id: UInt32, _ numbers: inout Numbers) {
            let isLarge = Int.random(in: 0..<3, using: &numbers) == 0
            let side = isLarge ? 110 : 8
            let pixels = PlayedPicture.noise(side * side * 4, seed: UInt32(stored.count + 1) &* 7919)
            let start = output.count

            for command in PlayedPicture.storing(id, width: side, height: side, pixels: pixels) {
                if output.count > start, Bool.random(using: &numbers) {
                    print(RelayPicturesDifferentialTests.texts.randomElement(using: &numbers) ?? "")
                }

                print(command)
            }

            stored.append((pixels, start, output.count))
        }
    }

    private func program(_ numbers: inout Numbers) -> Program {
        var program = Program()
        var isOnAlternateScreen = false

        for _ in 1...45 {
            let id = UInt32.random(in: 1...5, using: &numbers)

            switch Int.random(in: 0..<20, using: &numbers) {
            case 0..<7:
                program.store(id, &numbers)

            case 7..<10:
                program.print(PlayedPicture.placing(id, more: Bool.random(using: &numbers) ? ",p=\(id + 1)" : ""))

            case 10:
                program.print("\u{1B}_Ga=d,d=I,q=2,i=\(id)\u{1B}\\")

            case 11:
                program.print("\u{1B}_Ga=d,d=i,q=2,i=\(id)\u{1B}\\")

            case 12:
                program.print(PlayedPicture.cells(color: "38;5;\(id)"))

            case 13:
                isOnAlternateScreen.toggle()
                program.print(isOnAlternateScreen ? "\u{1B}[?1049h" : "\u{1B}[?1049l")

            case 14:
                program.print(Self.erases.randomElement(using: &numbers) ?? "")

            default:
                program.print(Self.texts.randomElement(using: &numbers) ?? "")
            }
        }

        return program
    }

    /// Where a window's terminal was painted: between these two places in the output, as
    /// the paint may have waited, and on which screen.
    private struct Painted {
        let from: Int
        var to: Int
        let isAlternateScreen: Bool
    }

    @Test(arguments: 1...60 as ClosedRange<UInt64>)
    func windowEndsUpWithThePicturesTheSessionHas(seed: UInt64) throws {
        var numbers = Numbers(state: seed)
        let program = program(&numbers)
        let headless = RelayScreen()
        var window: ViewlessTerminal?
        var painted: Painted?
        var askedAt = 0
        var answered: [UInt8] = []
        var read = 0

        headless.pictureLimit = 8 << 20
        headless.windowIsSwiftTerm = true
        _ = headless.detach()

        let attaches = Set((1...2).map { _ in Int.random(in: 0..<max(program.output.count, 1), using: &numbers) })
        var due = attaches.sorted()

        func take(_ paints: [RelayPaint], at place: Int) {
            guard let paint = paints.last else {
                return
            }

            window = .painted(with: paint)
            painted = Painted(from: askedAt, to: place, isAlternateScreen: paint.isShowingAlternateScreen)
        }

        while read < program.output.count {
            if let next = due.first, next <= read {
                due.removeFirst()
                askedAt = read
                take(headless.attach(), at: read)
            }

            let chunk = program.output[read...].prefix(Int.random(in: 1...3000, using: &numbers))

            read += chunk.count

            let (output, _) = headless.read(chunk)

            take(headless.takePaintsWhereTheWaitEnded(), at: read)
            answered += window?.feed(output) ?? []

            for _ in 0..<Int.random(in: 0...2, using: &numbers) {
                answered += window?.feed(headless.nextPiece()) ?? []
            }

            // An erase in the middle of a picture of the session's, which the program's own
            // seldom hit. It is no part of the output, so that the places in it stay.
            let isHalfSent = headless.pictures?.hasBegun == true && headless.splitter.isBetweenSequences

            if isHalfSent, Int.random(in: 0..<3, using: &numbers) == 0 {
                let erase = Self.erases.randomElement(using: &numbers) ?? ""

                answered += window?.feed(headless.read(Array(erase.utf8)[...]).window) ?? []
            }
        }

        if !due.isEmpty {
            askedAt = read
            take(headless.attach(), at: read)
        }

        take(headless.endTheWaitToAttach(), at: read)

        while headless.canSendAPiece {
            answered += window?.feed(headless.nextPiece()) ?? []
        }

        let terminal = try #require(window)
        let place = try #require(painted)
        let session = ViewlessTerminal(of: headless)
        let theirs = session.pictures
        let ours = terminal.pictures

        #expect(answered.isEmpty)
        #expect(terminal.fingerprint == session.fingerprint)

        for (id, picture) in ours {
            #expect(picture == theirs[id], "picture \(id) is not as the session has it")
        }

        let isOnAnotherScreen = session.terminal.isCurrentBufferAlternate != place.isAlternateScreen

        for (id, picture) in theirs where ours[id] == nil {
            let origin = try #require(program.stored.last { $0.pixels == picture.pixels })
            let wasArriving = origin.from < place.to && origin.to > place.from
            let isFromBeforeOnAnotherScreen = isOnAnotherScreen && origin.from < place.to

            #expect(
                wasArriving || isFromBeforeOnAnotherScreen,
                "picture \(id), stored from \(origin.from) to \(origin.to), is missing: painted from \(place.from) to \(place.to)"
            )
        }
    }
}
