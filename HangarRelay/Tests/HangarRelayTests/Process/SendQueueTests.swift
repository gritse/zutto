//
//  SendQueueTests.swift
//  HangarTests
//

import Testing
@testable import HangarRelay
@testable import HangarRelayTestSupport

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

    /// The limit is on what waits already: once that much does, nothing more is taken.
    @Test func nothingIsTakenOnceTheLimitWaits() {
        var queue = SendQueue(limit: 4)

        let fourFit = queue.append([1, 2, 3, 4])
        let oneMoreIsTaken = queue.append([5])
        let countAfterTheRefusal = queue.count
        let drained = drain(&queue, by: 3)

        #expect(fourFit)
        #expect(!oneMoreIsTaken)
        #expect(countAfterTheRefusal == 4)
        #expect(drained == [1, 2, 3, 4])
    }

    /// A paste goes out in one send, and can be larger than any limit: an empty queue
    /// takes it whole, and a peer that reads gets all of it.
    @Test func oneSendLargerThanTheLimitIsTakenWholeByAnEmptyQueue() {
        var queue = SendQueue(limit: 4)

        let isTaken = queue.append([1, 2, 3, 4, 5, 6, 7, 8, 9])
        let count = queue.count
        let nextIsTaken = queue.append([10])
        let drained = drain(&queue, by: 4)

        #expect(isTaken)
        #expect(count == 9)
        #expect(!nextIsTaken)
        #expect(drained == [1, 2, 3, 4, 5, 6, 7, 8, 9])
    }

    /// A little that waits, such as a credit, does not make a large send one too many.
    @Test func sendThatPassesTheLimitIsTakenWholeWhileLessThanTheLimitWaits() {
        var queue = SendQueue(limit: 4)

        let threeFit = queue.append([1, 2, 3])
        let fiveMoreAreTaken = queue.append([4, 5, 6, 7, 8])
        let count = queue.count
        let nextIsTaken = queue.append([9])
        let drained = drain(&queue, by: 3)

        #expect(threeFit)
        #expect(fiveMoreAreTaken)
        #expect(count == 8)
        #expect(!nextIsTaken)
        #expect(drained == [1, 2, 3, 4, 5, 6, 7, 8])
    }

    /// Room that was written out is room again.
    @Test func whatWasWrittenMakesRoom() {
        var queue = filled(limit: 4, with: [[1, 2, 3, 4]])

        let isRefusedWhileFull = !queue.append([5])

        queue.consume(1)

        let isTakenAfterAWrite = queue.append([5, 6, 7])
        let drained = drain(&queue, by: 2)

        #expect(isRefusedWhileFull)
        #expect(isTakenAfterAWrite)
        #expect(drained == [2, 3, 4, 5, 6, 7])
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
