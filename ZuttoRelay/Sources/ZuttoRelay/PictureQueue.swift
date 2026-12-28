//
//  PictureQueue.swift
//  Zutto
//

import SwiftTerm

/// The pictures a window's terminal is still to get after its paint: those the headless
/// terminal had stored on the screen that was painted, in pieces small enough that what
/// the shell prints next never waits long behind one.
///
/// Those that cells on the screen show go first, and then the others, the newest first
/// each: after an erase the ones a program did not send again are the oldest, and may be
/// all there is to see. One that is larger than the bytes the window has left for
/// pictures is passed over. A picture comes with its placements for placeholder
/// cells, as they are when it is finished, each of those that say the same once, and one
/// that is not placed comes as well, as a program may place it later. One that is placed
/// at a position alone is left out.
///
/// A terminal that is full lets go of the picture that was stored or placed the longest
/// ago, which after this would be the newest. So the last piece brings the window's
/// pictures into the order the headless terminal used them in, as far as its placements
/// tell (`PictureSequences.using`, `newestUsedFirst`): for a window whose terminal is
/// SwiftTerm, as another one may take that piece for something else.
///
/// Whoever holds it tells it what the headless terminal has before and after each read,
/// and it lets go of what the program took away or sent anew: a picture that was sent anew
/// reached the window by itself. A picture that was begun and cannot go on is given up,
/// so that no other graphics command is joined to it, and begun again later if it is still
/// there. So is one that an erase of the screen found unfinished: the headless terminal
/// keeps a picture in placeholder cells then, and the window's had only a part of it. What
/// was sent of it counts, so that all of it together stays within what the window takes,
/// and one that does not fit any more then is left out for good.
nonisolated struct PictureQueue {
    /// How many bytes a piece has at most.
    static let pieceSize = 32 << 10

    /// A picture as it was at the paint, or at the last look before a read.
    private struct Entry {
        let id: UInt32
        var generation: UInt64
    }

    /// The picture that is unfinished in the window's terminal.
    private struct Begun {
        var entry: Entry

        /// Its sequences that were not sent yet: one at least.
        var rest: ArraySlice<[UInt8]>

        /// Whether the headless terminal still has it as it was.
        var isStillThere = true

        /// Whether the window's terminal may have dropped what it had of it.
        var isCutOff = false
    }

    /// The picture the window's terminal has, but not all of its placements.
    private struct Placed {
        var entry: Entry
        var rest: ArraySlice<Placement>
    }

    private struct Placement {
        /// What tells it from every other one of the headless terminal's.
        let number: UInt64
        let sequence: [UInt8]
    }

    /// Whether these are the pictures of the screen a full-screen program draws on.
    private let areOnAlternateScreen: Bool

    /// Whether the last piece puts the pictures in order.
    private let putsInOrder: Bool

    /// The pictures not begun yet, in the order they go.
    private var waiting: [Entry]

    private var begun: Begun?
    private var placed: Placed?

    /// Whether the window's terminal has its pictures in another order than the headless
    /// one, as one of them was sent.
    private var owesTheOrder = false

    /// How many more bytes of pictures the window takes.
    private var room: Int

    /// - Parameters:
    ///   - snapshot: What the headless terminal has at the paint.
    ///   - shown: The IDs of the pictures that cells on the screen show then.
    ///   - isAlternateScreen: Whether that is of a full-screen program's screen.
    ///   - limit: How many bytes of pictures the window takes.
    ///   - putsInOrder: Whether the last piece puts them in order.
    init(
        _ snapshot: KittyGraphicsRenderSnapshot,
        shown: Set<UInt32>,
        isAlternateScreen: Bool,
        limit: Int,
        putsInOrder: Bool
    ) {
        areOnAlternateScreen = isAlternateScreen
        self.putsInOrder = putsInOrder
        room = limit

        let newestFirst = snapshot.imagesById.values
            .sorted { $0.contentGeneration > $1.contentGeneration }
            .map { Entry(id: $0.imageId, generation: $0.contentGeneration) }

        waiting = newestFirst.filter { shown.contains($0.id) } + newestFirst.filter { !shown.contains($0.id) }
    }

    /// Whether a picture is unfinished in the window's terminal.
    var hasBegun: Bool {
        begun != nil
    }

    /// Whether nothing is left to be sent, on either screen.
    var isDone: Bool {
        begun == nil && !hasMoreOfItsScreen
    }

    /// Whether there is something to send while this screen is shown. A picture that is
    /// unfinished is seen to on either.
    func hasMore(isAlternateScreen: Bool) -> Bool {
        begun != nil || (hasMoreOfItsScreen && isAlternateScreen == areOnAlternateScreen)
    }

    private var hasMoreOfItsScreen: Bool {
        placed != nil || !waiting.isEmpty || owesTheOrder
    }

    // MARK: What becomes of the pictures

    /// Before a read: what the pictures are now. An animation goes from frame to frame
    /// by itself, and is the same picture all the same.
    mutating func look(at snapshot: KittyGraphicsRenderSnapshot, isAlternateScreen: Bool) {
        guard isAlternateScreen == areOnAlternateScreen else {
            return
        }

        func now(_ entry: Entry) -> UInt64 {
            snapshot.imagesById[entry.id]?.contentGeneration ?? entry.generation
        }

        for index in waiting.indices {
            waiting[index].generation = now(waiting[index])
        }

        if let entry = begun?.entry {
            begun?.entry.generation = now(entry)
        }

        if let entry = placed?.entry {
            placed?.entry.generation = now(entry)
        }
    }

    /// After a read: lets go of the pictures and the placements it took away or changed.
    /// Those of a full-screen program's screen go with it, as a terminal clears them when
    /// that screen is shown again.
    mutating func followRead(_ snapshot: KittyGraphicsRenderSnapshot, isAlternateScreen: Bool) {
        guard isAlternateScreen == areOnAlternateScreen else {
            if areOnAlternateScreen {
                waiting = []
                placed = nil
                owesTheOrder = false
                begun?.isStillThere = false
            }

            return
        }

        func isAsItWas(_ entry: Entry) -> Bool {
            snapshot.imagesById[entry.id]?.contentGeneration == entry.generation
        }

        waiting.removeAll { !isAsItWas($0) }

        if let entry = begun?.entry, !isAsItWas(entry) {
            begun?.isStillThere = false
        }

        if let picture = placed {
            let numbers = Set(snapshot.placements.map(\.insertionOrder))
            let rest = picture.rest.filter { numbers.contains($0.number) }

            placed = rest.isEmpty || !isAsItWas(picture.entry) ? nil : Placed(entry: picture.entry, rest: rest[...])
        }
    }

    /// The screen was erased, whichever is shown, before `followRead` for the same read.
    /// The window's terminal then dropped what it had of an unfinished picture. One whose
    /// placements are still coming it keeps, as it has one of them at least (`send`).
    mutating func screenWasErased() {
        begun?.isCutOff = true
    }

    /// Gives up the picture that is unfinished, if one is: it is the next to be begun
    /// again, unless it is gone.
    ///
    /// - Returns: What ends it in the window's terminal, or nothing.
    mutating func giveUpTheBegunPicture() -> [UInt8] {
        guard let picture = begun else {
            return []
        }

        begun = nil

        if picture.isStillThere {
            waiting.insert(picture.entry, at: 0)
        }

        return PictureSequences.givingUp(picture.entry.id)
    }

    // MARK: The pieces

    /// The next piece for the window's terminal, which is between sequences and in the
    /// middle of no picture of a program's.
    ///
    /// At most one picture is made ready at a time, as that takes a while for a large one
    /// and what the shell prints waits meanwhile. One that turns out not to fit is
    /// nothing to send, though more may be left (`hasMore`).
    ///
    /// - Parameter snapshot: What the headless terminal has now.
    mutating func nextPiece(of snapshot: KittyGraphicsRenderSnapshot, isAlternateScreen: Bool) -> [UInt8] {
        if let picture = begun {
            guard picture.isStillThere, !picture.isCutOff, isAlternateScreen == areOnAlternateScreen else {
                return giveUpTheBegunPicture()
            }

            return send(picture.rest, of: picture.entry, snapshot)
        }

        guard isAlternateScreen == areOnAlternateScreen else {
            return []
        }

        if let picture = placed {
            var piece: [UInt8] = []

            place(picture.rest, of: picture.entry, in: &piece)
            room -= piece.count

            return piece
        }

        while !waiting.isEmpty {
            let entry = waiting.removeFirst()

            guard let image = snapshot.imagesById[entry.id], !Self.isAtAPositionAlone(entry, in: snapshot) else {
                continue
            }

            guard let sequences = sequences(storing: image, in: snapshot) else {
                return []
            }

            return send(sequences[...], of: entry, snapshot)
        }

        return owesTheOrder ? order(of: snapshot) : []
    }

    private static func isAtAPositionAlone(_ entry: Entry, in snapshot: KittyGraphicsRenderSnapshot) -> Bool {
        let placements = snapshot.placements.filter { $0.imageId == entry.id }

        return !placements.isEmpty && !placements.contains(where: \.isVirtual)
    }

    /// The sequences that store a picture, or `nil` for one that does not fit with its
    /// placements and with what puts the pictures in order at the end.
    private func sequences(storing image: KittyGraphicsRenderImage, in snapshot: KittyGraphicsRenderSnapshot) -> [[UInt8]]? {
        let placements = Self.placements(of: image.imageId, in: snapshot).reduce(0) { $0 + $1.sequence.count }
        let pictures = snapshot.imagesById.count
        let order = putsInOrder && pictures > 1 ? min(pictures * PictureSequences.longestUse, Self.pieceSize) : 0

        return PictureSequences.storing(image, within: room - placements - order)
    }

    /// Takes as many of the sequences as make a piece, and behind the last one of the
    /// picture its placements, as many as go with it: one at least, for which the last one
    /// waits if need be. A picture without one would go with the next erase of the screen
    /// or of the scrollback.
    private mutating func send(_ sequences: ArraySlice<[UInt8]>, of entry: Entry, _ snapshot: KittyGraphicsRenderSnapshot) -> [UInt8] {
        let placement = Self.placements(of: entry.id, in: snapshot).first?.sequence.count ?? 0
        var piece: [UInt8] = []
        var rest = sequences

        while let next = rest.first, piece.count + next.count + (rest.count == 1 ? placement : 0) <= Self.pieceSize {
            piece += next
            rest = rest.dropFirst()
        }

        if rest.isEmpty {
            begun = nil

            // With one picture there is no order, and one that a program stores later is
            // the later one in both terminals.
            owesTheOrder = owesTheOrder || (putsInOrder && snapshot.imagesById.count > 1)

            place(Self.placements(of: entry.id, in: snapshot)[...], of: entry, in: &piece)
        } else {
            begun = Begun(entry: entry, rest: rest)
        }

        room -= piece.count

        return piece
    }

    /// Puts as many of the placements into the piece as go in, and keeps the rest for
    /// the next one. Those the window takes no more bytes for are left out.
    private mutating func place(_ placements: ArraySlice<Placement>, of entry: Entry, in piece: inout [UInt8]) {
        var rest = placements

        while let next = rest.first, piece.count + next.sequence.count <= min(Self.pieceSize, room) {
            piece += next.sequence
            rest = rest.dropFirst()
        }

        let isFull = rest.first.map { piece.count + $0.sequence.count > room } ?? false

        placed = rest.isEmpty || isFull ? nil : Placed(entry: entry, rest: rest)
    }

    /// The placements of a picture for placeholder cells. Of those that say the same the
    /// first alone, which is the one a terminal takes for a cell: a program that places a
    /// picture anew each time it draws, without an ID, leaves one more behind each time.
    private static func placements(of imageId: UInt32, in snapshot: KittyGraphicsRenderSnapshot) -> [Placement] {
        var seen: Set<[UInt8]> = []

        return snapshot.placements
            .filter { $0.imageId == imageId && $0.isVirtual }
            .map { Placement(number: $0.insertionOrder, sequence: PictureSequences.placingForPlaceholders($0)) }
            .filter { seen.insert($0.sequence).inserted }
    }

    // MARK: The order

    /// Uses each picture the headless terminal has once, in the order it stored or placed
    /// them last, those a program sent since among them. All in one piece, as the order
    /// may change with what a program does in between: where there are more than go into
    /// one, the newest, and the others then stay behind them.
    private mutating func order(of snapshot: KittyGraphicsRenderSnapshot) -> [UInt8] {
        var sequences: [[UInt8]] = []
        var size = 0

        owesTheOrder = false

        for image in Self.newestUsedFirst(snapshot) {
            let sequence = PictureSequences.using(image)

            guard size + sequence.count <= min(Self.pieceSize, room) else {
                break
            }

            sequences.append(sequence)
            size += sequence.count
        }

        room -= size

        return Array(sequences.reversed().joined())
    }

    /// The pictures, the one stored or placed last first. A placed one was placed after
    /// it was stored, and its placements are numbered in their order. Those that are not
    /// placed are behind all others, as a terminal lets go of them first.
    ///
    /// SwiftTerm itself goes by a count of uses that its snapshot does not have, so two
    /// cases differ: a picture whose latest placement was taken away counts by the one
    /// before, and one sent as transient (`N=1`), which a terminal lets go of before all
    /// others, counts as any.
    private static func newestUsedFirst(_ snapshot: KittyGraphicsRenderSnapshot) -> [KittyGraphicsRenderImage] {
        var placedLast: [UInt32: UInt64] = [:]

        for placement in snapshot.placements {
            placedLast[placement.imageId] = max(placedLast[placement.imageId] ?? 0, placement.insertionOrder)
        }

        return snapshot.imagesById.values.sorted { left, right in
            switch (placedLast[left.imageId], placedLast[right.imageId]) {
            case (let left?, let right?):
                left > right

            case (nil, nil):
                left.contentGeneration > right.contentGeneration

            case (let left, _):
                left != nil
            }
        }
    }
}
