//
//  ProgramQuestionsTests.swift
//  ZuttoRelayTests
//

import Testing
@testable import ZuttoRelay

/// When a record that stays blocked asks something else than before. Moments are whole seconds.
struct ProgramQuestionsTests {
    private var questions = ProgramQuestions()

    private mutating func take(_ message: String?, kind: String? = "permission", id: String = "", isBlocked: Bool = true, at second: Double?) -> Bool {
        let report = ProgramQuestions.Report(id: id, isBlocked: isBlocked, kind: kind, message: message)

        return questions.take([report], at: second.map { Int($0 * 1_000) }) == [id]
    }

    @Test mutating func anotherMessageOrKindIsAnotherQuestion() {
        #expect(!take("a", at: 0))
        #expect(!take("a", at: 100))
        #expect(take("b", at: 200))
        #expect(!take("b", at: 300))
        #expect(take("b", kind: "question", at: 400))
        #expect(take("a", kind: "auth", at: 500))
    }

    /// A program that says more of its question, or less, asks the same one; and it is still known
    /// by what was said of it before.
    @Test mutating func moreOrLessThatIsSaidIsTheSameQuestion() {
        #expect(!take(nil, kind: nil, at: 0))
        #expect(!take(nil, at: 100))
        #expect(!take("a", at: 200))
        #expect(!take(nil, kind: nil, at: 300))
        #expect(!take("a", at: 400))
        #expect(!take(nil, at: 500))
        #expect(take("b", at: 600))
    }

    /// What a program says while it is not blocked asks nothing, and a question after it is the first.
    @Test mutating func onlyWhatIsBlockedAsks() {
        #expect(!take("a", isBlocked: false, at: 0))
        #expect(!take("b", isBlocked: false, at: 100))
        #expect(!take("c", at: 200))
        #expect(!take("c", isBlocked: false, at: 300))
        #expect(!take("d", at: 400))
    }

    /// The program's own record and its tasks ask apart from one another.
    @Test mutating func eachRecordAsksForItself() {
        func report(_ id: String, _ message: String) -> ProgramQuestions.Report {
            ProgramQuestions.Report(id: id, isBlocked: true, kind: nil, message: message)
        }

        #expect(questions.take([report("", "a"), report("1", "b"), report("2", "c")], at: 0) == [])
        #expect(questions.take([report("", "b"), report("1", "b"), report("2", "a")], at: 100_000) == ["", "2"])
        // One that went and came is new by itself.
        #expect(questions.take([report("", "b")], at: 200_000) == [])
        #expect(questions.take([report("", "b"), report("1", "z")], at: 300_000) == [])
    }

    /// A countdown is one question however long it runs, and so are three questions that are
    /// answered one right after the other but for the first of them.
    @Test mutating func whatChangesFastIsOneQuestion() {
        for second in 0..<900 {
            #expect(!take("Goes on in \(900 - second) s", at: Double(second)))
        }

        #expect(!take("Goes on in 0 s", at: 900))
        #expect(take("a", at: 919))
        #expect(!take("b", at: 921))
        #expect(!take("c", at: 923))
        #expect(take("d", at: 933))
    }

    /// Without a clock, or with one that was set back, nobody can say how long one stood.
    @Test mutating func clockThatSaysNothingBeginsNothing() {
        #expect(!take("a", at: nil))
        #expect(!take("b", at: 100))
        #expect(!take("c", at: nil))
        #expect(!take("d", at: 200))
        #expect(!take("e", at: 50))
        #expect(take("f", at: 60))
    }
}
