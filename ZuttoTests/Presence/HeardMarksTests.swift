//
//  HeardMarksTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// Which mark an app had when: never a later one than it had, and the older one in doubt.
struct HeardMarksTests {
    private static func at(_ second: Double) -> Duration {
        .seconds(second)
    }

    @Test func markOfAMomentIsTheLastOneFromBefore() {
        var marks = HeardMarks()

        #expect(marks.mark(at: Self.at(100)) == nil)
        marks.hear("a", at: Self.at(10))
        marks.hear("b", at: Self.at(20))
        // Heard again it is as old as it was.
        marks.hear("b", at: Self.at(30))
        #expect(marks.last == "b")
        #expect([9.9, 10, 19.9, 20, 25, 99].map { marks.mark(at: Self.at($0)) } == [nil, "a", "a", "b", "b", "b"])
    }

    /// What no later input can be about goes, and the one the last input is about stays.
    @Test func marksFromBeforeTheLastInputGo() {
        var marks = HeardMarks()

        for (index, mark) in ["a", "b", "c", "d"].enumerated() {
            marks.hear(mark, at: Self.at(Double(index) * 10))
        }

        marks.forget(before: Self.at(15))
        #expect([5, 15, 20, 30].map { marks.mark(at: Self.at($0)) } == [nil, "b", "c", "d"])
        marks.forget(before: Self.at(-1))
        #expect(marks.mark(at: Self.at(15)) == "b")
    }

    /// Hours without an input, and more marks than are kept: it says an older one, never a newer.
    @Test func whatIsNotKeptIsNeverSaidTooNew() {
        var marks = HeardMarks()

        for number in 0..<200 {
            marks.hear("\(number)", at: Self.at(Double(number)))
        }

        #expect(marks.last == "199")
        #expect(marks.mark(at: Self.at(0)) == "0")

        for moment in 0..<250 {
            let mark = marks.mark(at: Self.at(Double(moment))).flatMap(Int.init)

            #expect(mark.map { $0 <= moment } == true)
        }
    }
}
