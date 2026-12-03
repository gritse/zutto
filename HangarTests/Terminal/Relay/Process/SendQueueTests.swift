//
//  SendQueueTests.swift
//  HangarTests
//

import Testing
@testable import Hangar

struct SendQueueTests {
    /// Everything that waits, taken from the head a few bytes at a time.
    private func drain(_ queue: inout SendQueue, by step: Int) -> [UInt8] {
        var bytes: [UInt8] = []

        while let head = queue.head {
            let taken = head.prefix(step)

            bytes += taken
            queue.consume(taken.count)
        }

        return bytes
    }

    /// A queue that holds these pieces, which all fit.
    private func filled(limit: Int = 100, with pieces: [[UInt8]]) -> SendQueue {
        var queue = SendQueue(limit: limit)

        for piece in pieces {
            _ = queue.append(piece)
        }

        return queue
    }

    @Test func queueThatWasGivenNothingIsEmpty() {
        var queue = SendQueue(limit: 10)

        #expect(queue.isEmpty)
        #expect(queue.count == 0)
        #expect(queue.head == nil)

        queue.consume(5)

        #expect(queue.isEmpty)
    }

    @Test func nothingToSendFitsAndLeavesTheQueueEmpty() {
        var queue = SendQueue(limit: 10)
        let fits = queue.append([])

        #expect(fits)
        #expect(queue.head == nil)
    }

    @Test func piecesComeOutInTheOrderTheyWentIn() {
        var queue = filled(with: [[1, 2, 3], [4], [5, 6]])

        #expect(queue.count == 6)
        #expect(queue.head.map(Array.init) == [1, 2, 3])

        let drained = drain(&queue, by: 100)

        #expect(drained == [1, 2, 3, 4, 5, 6])
        #expect(queue.isEmpty)
    }

    /// A pipe takes what fits, which need not be a whole piece.
    @Test func writeThatEndsInsideAPieceLeavesTheRestOfItAtTheHead() {
        var queue = filled(with: [[1, 2, 3, 4, 5], [6, 7]])

        queue.consume(2)

        #expect(queue.count == 5)
        #expect(queue.head.map(Array.init) == [3, 4, 5])

        queue.consume(3)

        #expect(queue.head.map(Array.init) == [6, 7])
    }

    @Test func writeThatCoversSeveralPiecesTakesThemAll() {
        var queue = filled(with: [[1, 2], [3, 4], [5, 6]])

        queue.consume(5)

        #expect(queue.count == 1)
        #expect(queue.head.map(Array.init) == [6])
    }

    @Test func moreThanWaitsIsAllOfIt() {
        var queue = filled(with: [[1, 2]])

        queue.consume(50)

        #expect(queue.isEmpty)
        #expect(queue.head == nil)
    }

    @Test func whatDoesNotFitIsRefusedAndNothingOfItIsTaken() {
        var queue = SendQueue(limit: 4)

        let threeFit = queue.append([1, 2, 3])
        let twoMoreFit = queue.append([4, 5])
        let countAfterTheRefusal = queue.count
        let oneMoreFits = queue.append([4])
        let anotherFits = queue.append([5])
        let drained = drain(&queue, by: 3)

        #expect(threeFit)
        #expect(!twoMoreFit)
        #expect(countAfterTheRefusal == 3)
        #expect(oneMoreFits)
        #expect(!anotherFits)
        #expect(drained == [1, 2, 3, 4])
    }

    /// Room that was written out is room again.
    @Test func whatWasWrittenMakesRoom() {
        var queue = filled(limit: 4, with: [[1, 2, 3, 4]])

        queue.consume(3)

        let fits = queue.append([5, 6, 7])
        let drained = drain(&queue, by: 2)

        #expect(fits)
        #expect(drained == [4, 5, 6, 7])
    }

    /// Many more pieces than are kept once written, taken while more are put in.
    @Test func thousandsOfPiecesStayInOrderWhileTheyAreTakenAndPutIn() {
        var queue = SendQueue(limit: 1 << 20)
        var expected: [UInt8] = []
        var taken: [UInt8] = []

        for number in 0..<5000 {
            let piece = [UInt8(truncatingIfNeeded: number), UInt8(truncatingIfNeeded: number >> 8), 7]

            _ = queue.append(piece)
            expected += piece

            // Two bytes out for every three in, so that the queue grows meanwhile.
            if let head = queue.head {
                let part = head.prefix(2)

                taken += part
                queue.consume(part.count)
            }
        }

        taken += drain(&queue, by: 5)

        #expect(taken == expected)
        #expect(queue.isEmpty)
    }
}
