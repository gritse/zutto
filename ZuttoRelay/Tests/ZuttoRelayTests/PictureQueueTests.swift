//
//  PictureQueueTests.swift
//  ZuttoTests
//

import Foundation
import SwiftTerm
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// Which stored pictures a window is sent, in which order and in what pieces, as values:
/// no terminal reads them here.
struct PictureQueueTests {
    /// A picture of one value, which is small once it is compressed. A higher ID is a
    /// newer one, unless `generation` says otherwise.
    private func image(_ id: UInt32, generation: UInt64? = nil) -> KittyGraphicsRenderImage {
        KittyGraphicsRenderImage(
            imageId: id,
            imageNumber: nil,
            width: 4,
            height: 4,
            rgba: [UInt8](repeating: UInt8(truncatingIfNeeded: id), count: 64),
            contentGeneration: generation ?? UInt64(id)
        )
    }

    /// A picture no compression makes smaller: 160 by 160 pixels, 102 400 bytes, and
    /// 136 536 in base64, which are five pieces.
    private func large(_ id: UInt32, generation: UInt64? = nil) -> KittyGraphicsRenderImage {
        KittyGraphicsRenderImage(
            imageId: id,
            imageNumber: nil,
            width: 160,
            height: 160,
            rgba: PlayedPicture.noise(160 * 160 * 4, seed: 1),
            contentGeneration: generation ?? UInt64(id)
        )
    }

    private func placement(
        of id: UInt32,
        placementId: UInt32 = 0,
        isVirtual: Bool = true,
        zIndex: Int32 = -3,
        number: UInt64 = 1
    ) -> KittyGraphicsRenderPlacement {
        KittyGraphicsRenderPlacement(
            token: 1,
            placementId: placementId,
            imageId: id,
            visibleSource: KittyGraphicsPixelRect(x: 1, y: 2, width: 3, height: 2),
            geometry: KittyGraphicsCellGeometry(column: 7, row: 8, columns: 5, rows: 6),
            pixelOffsetX: 9,
            pixelOffsetY: 10,
            zIndex: zIndex,
            isVirtual: isVirtual,
            insertionOrder: number
        )
    }

    private func snapshot(
        _ images: [KittyGraphicsRenderImage],
        _ placements: [KittyGraphicsRenderPlacement] = []
    ) -> KittyGraphicsRenderSnapshot {
        KittyGraphicsRenderSnapshot(
            storageGeneration: 1,
            imagesById: Dictionary(uniqueKeysWithValues: images.map { ($0.imageId, $0) }),
            placements: placements
        )
    }

    private func queue(
        _ snapshot: KittyGraphicsRenderSnapshot,
        shown: Set<UInt32> = [],
        limit: Int = 8 << 20,
        putsInOrder: Bool = true
    ) -> PictureQueue {
        PictureQueue(snapshot, shown: shown, isAlternateScreen: false, limit: limit, putsInOrder: putsInOrder)
    }

    /// What puts the pictures in order at the end, the one used last at the end.
    private func order(_ ids: UInt32...) -> [UInt8] {
        ids.flatMap { Array("\u{1B}_Ga=p,U=1,q=2,i=\($0),c=1,r=1,x=4\u{1B}\\".utf8) }
    }

    /// Every piece the queue has for a terminal that stays as `snapshot` says.
    private func pieces(of queue: inout PictureQueue, _ snapshot: KittyGraphicsRenderSnapshot) -> [[UInt8]] {
        var pieces: [[UInt8]] = []

        while queue.hasMore(isAlternateScreen: false) {
            let piece = queue.nextPiece(of: snapshot, isAlternateScreen: false)

            // Nothing for a picture that is left out: there may be more.
            if !piece.isEmpty {
                pieces.append(piece)
            }
        }

        return pieces
    }

    private func bytes(storing image: KittyGraphicsRenderImage) -> [UInt8] {
        (PictureSequences.storing(image) ?? []).flatMap(\.self)
    }

    // MARK: Which, and in which order

    @Test func newestPictureGoesFirst() {
        let stored = snapshot([image(1), image(3), image(2)])
        var queue = queue(stored)

        #expect(pieces(of: &queue, stored) == [
            bytes(storing: image(3)), bytes(storing: image(2)), bytes(storing: image(1)), order(1, 2, 3),
        ])
        #expect(queue.isDone)
    }

    /// Those on the screen are the first to find room, the newest of them first, and then
    /// the others. In the end the order is the same one whichever went first.
    @Test func picturesOnTheScreenGoBeforeNewerOnes() {
        let stored = snapshot([image(1), image(2), image(3), image(4)])
        var queue = queue(stored, shown: [1, 3, 9])

        #expect(pieces(of: &queue, stored) == [
            bytes(storing: image(3)), bytes(storing: image(1)), bytes(storing: image(4)), bytes(storing: image(2)), order(1, 2, 3, 4),
        ])
    }

    /// One that is too large is passed over for the next one, and what was sent never
    /// goes past the limit, which is met to the byte. What puts them in order is
    /// counted too, and has its room kept.
    @Test func picturesAreSentWithinWhatTheWindowTakes() {
        let stored = snapshot([image(1), image(2), large(3)])
        let two = bytes(storing: image(1)).count + bytes(storing: image(2)).count + 3 * PictureSequences.longestUse
        var enough = queue(stored, limit: two)
        var short = queue(stored, limit: two - 1)
        var none = queue(stored, limit: 0)

        let last = [order(1, 2), Array("\u{1B}_Ga=p,U=1,q=2,i=3,c=1,r=1,x=160\u{1B}\\".utf8)].flatMap(\.self)

        #expect(pieces(of: &enough, stored).flatMap(\.self) == bytes(storing: image(2)) + bytes(storing: image(1)) + last)
        #expect(pieces(of: &short, stored).flatMap(\.self) == bytes(storing: image(2)) + last)
        #expect(pieces(of: &none, stored).isEmpty)
        #expect(none.isDone)
    }

    /// One picture is tried at a time, also when it does not fit, so that what the shell
    /// prints comes in between.
    @Test func oneTurnTriesOnePictureAlone() {
        let stored = snapshot([image(1), large(2), large(3)])
        var queue = queue(stored, limit: 10_000)

        #expect(queue.nextPiece(of: stored, isAlternateScreen: false).isEmpty)
        #expect(queue.hasMore(isAlternateScreen: false))
        #expect(queue.nextPiece(of: stored, isAlternateScreen: false).isEmpty)
        #expect(queue.hasMore(isAlternateScreen: false))
        #expect(queue.nextPiece(of: stored, isAlternateScreen: false) == bytes(storing: image(1)))
    }

    /// A program that places a picture anew each time it draws, without an ID, leaves
    /// one more placement behind each time: one of them is sent.
    @Test func placementsThatSayTheSameAreSentOnce() {
        let placements = (1...3000).map { placement(of: 1, number: UInt64($0)) }
        let stored = snapshot([image(1)], placements)
        var queue = queue(stored)

        #expect(pieces(of: &queue, stored) == [bytes(storing: image(1)) + PictureSequences.placingForPlaceholders(placements[0])])
    }

    /// Placements that differ are as many as a program likes, and no piece is larger for
    /// it.
    @Test func manyPlacementsComeInPiecesToo() {
        let placements = (1...3000).map { placement(of: 1, zIndex: Int32($0), number: UInt64($0)) }
        let stored = snapshot([image(1)], placements)
        var queue = queue(stored)
        let pieces = pieces(of: &queue, stored)

        #expect(pieces.count > 5)
        #expect(pieces.allSatisfy { $0.count <= PictureQueue.pieceSize })
        #expect(pieces.flatMap(\.self) == bytes(storing: image(1)) + placements.flatMap(PictureSequences.placingForPlaceholders))
    }

    /// Pictures of 6090 to 6140 pixels in a row, some of which fill a piece so far that no
    /// placement fits behind them. The last sequence then comes with the placement, in the
    /// next piece: a picture without one would go with an erase in between.
    @Test func pictureIsNeverSentToItsEndWithoutAPlacement() {
        let size = PictureSequences.placingForPlaceholders(placement(of: 1)).count
        var tight = 0

        for width in 6090...6140 {
            let picture = KittyGraphicsRenderImage(
                imageId: 1,
                imageNumber: nil,
                width: width,
                height: 1,
                rgba: PlayedPicture.noise(width * 4, seed: 1),
                contentGeneration: 1
            )
            let stored = snapshot([picture], [placement(of: 1)])
            var queue = queue(stored)
            let pieces = pieces(of: &queue, stored)
            let ends = pieces.filter { String(decoding: $0, as: UTF8.self).contains("m=0;") }

            #expect(ends.count == 1)
            #expect(ends.allSatisfy { String(decoding: $0, as: UTF8.self).contains("a=p,U=1,") })
            #expect(pieces.allSatisfy { $0.count <= PictureQueue.pieceSize })

            let room = PictureQueue.pieceSize - bytes(storing: picture).count

            tight += (0..<size).contains(room) ? 1 : 0
        }

        #expect(tight > 0)
    }

    /// Between two of those pieces the program took all but the last placement away: the
    /// others do not come back.
    @Test func placementThatWasTakenAwayMeanwhileIsNotSent() {
        let placements = (1...3000).map { placement(of: 1, zIndex: Int32($0), number: UInt64($0)) }
        let before = snapshot([image(1)], placements)
        let after = snapshot([image(1)], [placements[2999]])
        var queue = queue(before)

        _ = queue.nextPiece(of: before, isAlternateScreen: false)
        queue.look(at: before, isAlternateScreen: false)
        queue.followRead(after, isAlternateScreen: false)

        #expect(pieces(of: &queue, after) == [PictureSequences.placingForPlaceholders(placements[2999])])
    }

    /// The order is that of the last use: a placed picture's is its last placement,
    /// and those that are not placed are behind all others. More pictures than go into
    /// one piece are the newest of them.
    @Test func orderIsThatOfTheLastUse() {
        let placed = snapshot(
            [image(1), image(2), image(3), image(4)],
            [placement(of: 1, number: 9), placement(of: 2, number: 3), placement(of: 2, placementId: 1, number: 5)]
        )
        let many = snapshot((1...250).flatMap { id in
            (0..<4).map { image(UInt32(id) + UInt32($0) * 256) }
        })
        var few = queue(placed)
        var all = queue(many)

        #expect(pieces(of: &few, placed).last == order(3, 4, 2, 1))

        let last = pieces(of: &all, many).last ?? []

        #expect(last.count <= PictureQueue.pieceSize)
        #expect(last.count > PictureQueue.pieceSize - PictureSequences.longestUse)
        #expect(last.suffix(order(1018).count) == order(1018)[...])
    }

    /// A window that is not known to take the order gets the pictures without it, and
    /// no room is kept for it.
    @Test func windowThatDoesNotTakeTheOrderGetsThePicturesAlone() {
        let stored = snapshot([image(1), image(2)])
        let both = [bytes(storing: image(2)), bytes(storing: image(1))]
        var queue = queue(stored, limit: both.joined().count, putsInOrder: false)

        #expect(pieces(of: &queue, stored) == both)
        #expect(queue.isDone)
    }

    /// There is no order of one picture.
    @Test func onePictureIsNotPutInOrder() {
        let stored = snapshot([image(1)])
        var queue = queue(stored)

        #expect(pieces(of: &queue, stored) == [bytes(storing: image(1))])
        #expect(queue.isDone)
    }

    /// The placements come with the last piece of their picture, and count with it.
    @Test func placementsForPlaceholdersComeWithTheirPicture() {
        let stored = snapshot([image(1)], [placement(of: 1), placement(of: 1, placementId: 4)])
        let expected = bytes(storing: image(1)) + Array((
            "\u{1B}_Ga=p,U=1,q=2,i=1,c=5,r=6,x=1,y=2,w=3,h=2,X=9,Y=10,z=-3\u{1B}\\"
                + "\u{1B}_Ga=p,U=1,q=2,i=1,p=4,c=5,r=6,x=1,y=2,w=3,h=2,X=9,Y=10,z=-3\u{1B}\\"
        ).utf8)
        var all = queue(stored, limit: expected.count)
        var none = queue(stored, limit: expected.count - 1)

        #expect(pieces(of: &all, stored) == [expected])
        #expect(pieces(of: &none, stored).isEmpty)
    }

    /// One that is placed at a position alone would only take the room of another. One
    /// that has both kinds of placement is sent, with those for placeholders.
    @Test func pictureThatIsPlacedAtAPositionAloneIsLeftOut() {
        let atAPosition = placement(of: 1, isVirtual: false)
        let alone = snapshot([image(1)], [atAPosition])
        let both = snapshot([image(1)], [atAPosition, placement(of: 1)])
        var first = queue(alone)
        var second = queue(both)

        #expect(pieces(of: &first, alone).isEmpty)
        #expect(pieces(of: &second, both) == [bytes(storing: image(1)) + PictureSequences.placingForPlaceholders(placement(of: 1))])
    }

    // MARK: Pieces

    @Test func largePictureComesInPiecesWhichAreItsSequencesInOrder() {
        let stored = snapshot([large(1)], [placement(of: 1)])
        var queue = queue(stored)
        let pieces = pieces(of: &queue, stored)

        #expect(pieces.count == 5)
        #expect(pieces.allSatisfy { $0.count <= PictureQueue.pieceSize })
        #expect(pieces.flatMap(\.self) == bytes(storing: large(1)) + PictureSequences.placingForPlaceholders(placement(of: 1)))
    }

    /// A picture that is given up is begun again from its first sequence, and what was
    /// sent of it in vain counts: all of it stays within the limit.
    @Test func pictureThatWasGivenUpIsBegunAgain() {
        let stored = snapshot([large(1)])
        let size = bytes(storing: large(1)).count
        var queue = queue(stored, limit: size + PictureQueue.pieceSize)

        #expect(queue.giveUpTheBegunPicture().isEmpty)

        let first = queue.nextPiece(of: stored, isAlternateScreen: false)

        #expect(queue.hasBegun)
        #expect(queue.giveUpTheBegunPicture() == Array("\u{1B}_Ga=d,d=i,q=2,i=1\u{1B}\\".utf8))
        #expect(!queue.hasBegun)

        let again = pieces(of: &queue, stored)

        #expect(again.first == first)
        #expect(again.flatMap(\.self) == bytes(storing: large(1)))
        #expect(first.count + again.reduce(0) { $0 + $1.count } <= size + PictureQueue.pieceSize)
    }

    @Test func pictureThatWasGivenUpTooOftenIsLeftOut() {
        let stored = snapshot([large(1)])
        var queue = queue(stored, limit: bytes(storing: large(1)).count)

        _ = queue.nextPiece(of: stored, isAlternateScreen: false)
        _ = queue.giveUpTheBegunPicture()

        #expect(pieces(of: &queue, stored).isEmpty)
    }

    // MARK: What the program does meanwhile

    /// Sent anew under its ID, the picture reached the window by itself; deleted, it is
    /// not to come back.
    @Test func pictureThatWasReplacedOrDeletedIsNotSent() {
        let before = snapshot([image(1), image(2), image(3)])
        let after = snapshot([image(1), image(2, generation: 9)])
        var queue = queue(before)

        queue.look(at: before, isAlternateScreen: false)
        queue.followRead(after, isAlternateScreen: false)

        #expect(pieces(of: &queue, after) == [bytes(storing: image(1)), order(1, 2)])
    }

    /// The same for one that was begun: it is ended, and not begun again.
    @Test(arguments: [true, false])
    func pictureThatWasBegunAndIsGoneIsGivenUpForGood(isReplaced: Bool) {
        let before = snapshot([large(1)])
        let after = snapshot(isReplaced ? [large(1, generation: 9)] : [])
        var queue = queue(before)

        _ = queue.nextPiece(of: before, isAlternateScreen: false)
        queue.look(at: before, isAlternateScreen: false)
        queue.followRead(after, isAlternateScreen: false)

        #expect(pieces(of: &queue, after) == [PictureSequences.givingUp(1)])
    }

    /// An erase of the screen has the window's terminal drop what it had of a picture that
    /// was unfinished: it is ended there and begun again.
    @Test func pictureThatAnEraseCutOffIsBegunAgain() {
        let stored = snapshot([large(1)], [placement(of: 1)])
        var queue = queue(stored)

        _ = queue.nextPiece(of: stored, isAlternateScreen: false)
        queue.look(at: stored, isAlternateScreen: false)
        queue.screenWasErased()
        queue.followRead(stored, isAlternateScreen: false)

        let sent = pieces(of: &queue, stored)

        #expect(sent.first == PictureSequences.givingUp(1))
        #expect(sent.dropFirst().flatMap(\.self)
            == bytes(storing: large(1)) + PictureSequences.placingForPlaceholders(placement(of: 1)))
    }

    /// One that is there, but not with all of its placements, outlives the erase, as it
    /// has one at least: it gets the others and is not sent again. If the program took it
    /// away with the erase, nothing more of it comes.
    @Test(arguments: [true, false])
    func pictureWhosePlacementsWereNotAllSentGetsTheOthersAfterAnErase(isStillThere: Bool) {
        let placements = (1...3000).map { placement(of: 1, zIndex: Int32($0), number: UInt64($0)) }
        let stored = snapshot([image(1)], placements)
        let after = isStillThere ? stored : snapshot([])
        var queue = queue(stored)

        let first = queue.nextPiece(of: stored, isAlternateScreen: false)

        queue.look(at: stored, isAlternateScreen: false)
        queue.screenWasErased()
        queue.followRead(after, isAlternateScreen: false)

        let rest = pieces(of: &queue, after).flatMap(\.self)
        let all = bytes(storing: image(1)) + placements.flatMap(PictureSequences.placingForPlaceholders)

        #expect(rest.isEmpty == !isStillThere)
        #expect(first + rest == (isStillThere ? all : first))
    }

    /// An animation goes on by itself, between two reads: it is the same picture.
    @Test func animationThatWentOnByItselfIsStillSent() {
        let atThePaint = snapshot([image(1)])
        let later = snapshot([image(1, generation: 7)])
        var queue = queue(atThePaint)

        queue.look(at: later, isAlternateScreen: false)
        queue.followRead(later, isAlternateScreen: false)

        #expect(pieces(of: &queue, later) == [bytes(storing: image(1))])
    }

    /// The pictures behind a full-screen program wait until it has left.
    @Test func picturesOfTheShellsScreenWaitWhileAnotherIsShown() {
        let stored = snapshot([large(1)])
        let other = snapshot([])
        var queue = queue(stored)

        _ = queue.nextPiece(of: stored, isAlternateScreen: false)
        queue.look(at: stored, isAlternateScreen: false)
        queue.followRead(other, isAlternateScreen: true)

        // What was begun would be stored on the other screen.
        #expect(queue.nextPiece(of: other, isAlternateScreen: true) == PictureSequences.givingUp(1))
        #expect(!queue.hasMore(isAlternateScreen: true))
        #expect(queue.nextPiece(of: other, isAlternateScreen: true).isEmpty)

        queue.look(at: other, isAlternateScreen: true)
        queue.followRead(stored, isAlternateScreen: false)

        #expect(pieces(of: &queue, stored).flatMap(\.self) == bytes(storing: large(1)))
    }

    /// Those of a full-screen program's screen go with it.
    @Test func picturesOfAFullScreenProgramGoWithItsScreen() {
        let stored = snapshot([image(1), image(2)])
        var queue = PictureQueue(stored, shown: [], isAlternateScreen: true, limit: 8 << 20, putsInOrder: true)

        queue.look(at: stored, isAlternateScreen: true)
        queue.followRead(snapshot([]), isAlternateScreen: false)

        #expect(!queue.hasMore(isAlternateScreen: true))
        #expect(!queue.hasMore(isAlternateScreen: false))
    }

    // MARK: The sequences of a picture

    /// Every sequence says `q=2`, which has a terminal answer none of them, and carries
    /// no more than the protocol allows.
    @Test func largePictureIsCutIntoSequencesThatAreNotAnswered() {
        let sequences = (PictureSequences.storing(large(5)) ?? []).map { String(decoding: $0, as: UTF8.self) }

        #expect(sequences.count == 34)
        #expect(sequences.first?.hasPrefix("\u{1B}_Ga=t,q=2,i=5,f=32,s=160,v=160,t=d,m=1;") == true)
        #expect(sequences.dropFirst().dropLast().allSatisfy { $0.hasPrefix("\u{1B}_Gq=2,m=1;") })
        #expect(sequences.last?.hasPrefix("\u{1B}_Gq=2,m=0;") == true)
        #expect(sequences.allSatisfy { $0.hasSuffix("\u{1B}\\") })
        #expect(sequences.allSatisfy { ($0.split(separator: ";").last?.utf8.count ?? 0) <= PictureSequences.chunkSize + 2 })
    }

    @Test func pixelsAreCompressedOnlyWhenThatMakesThemSmaller() throws {
        let plain = try #require(PictureCompression.compressed([UInt8](repeating: 1, count: 4096)))

        #expect(plain.count < 100)
        #expect(PictureCompression.compressed([]) == nil)
        #expect(PictureCompression.compressed([1]) == nil)
        #expect(PictureCompression.compressed([1, 2, 3, 4]) == nil)
        #expect(String(decoding: bytes(storing: image(1)), as: UTF8.self).contains(",t=d,o=z,m=0;"))
    }

    /// A picture is made ready only as far as there is room for it, to the byte.
    @Test func pictureThatIsLargerThanTheRoomIsNotMadeReady() {
        let size = bytes(storing: large(1)).count
        let small = bytes(storing: image(1)).count

        #expect(PictureSequences.storing(large(1), within: size)?.count == 34)
        #expect(PictureSequences.storing(large(1), within: size - 1) == nil)
        #expect(PictureSequences.storing(image(1), within: small) != nil)
        #expect(PictureSequences.storing(image(1), within: small - 1) == nil)
        #expect(PictureSequences.storing(image(1), within: -5) == nil)
        #expect(PictureCompression.compressed([UInt8](repeating: 1, count: 4096), within: 5) == nil)
    }
}
