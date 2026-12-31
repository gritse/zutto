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

    /// Another question is known by its own words alone, and not by those of the one before.
    @Test mutating func nextQuestionForgetsWhatTheOneBeforeSaid() {
        #expect(!take("a", at: 0))
        #expect(take(nil, kind: "question", at: 100))
        #expect(!take("b", kind: "question", at: 200))
        #expect(take("c", kind: "question", at: 300))
        #expect(take("d", kind: "auth", at: 400))
        #expect(!take(nil, kind: "auth", at: 500))
        #expect(!take("d", kind: "auth", at: 600))
    }

    /// A countdown is one question after its first steps, however often it steps and however long.
    @Test(arguments: [1, 3, 9])
    mutating func countdownIsNewThreeTimes(step: Int) {
        let renewed = stride(from: 0, through: 900, by: step).filter { take("Goes on in \(900 - $0) s", at: Double($0)) }

        #expect(renewed == [step, 2 * step, 3 * step])
        // The last of it stands, and the next question is one of its own.
        #expect(take("a", at: 911))
    }

    /// Questions that are answered one right after the other are each their own, but for the fourth
    /// that comes quickly. One that stood for ten seconds has the count begin anew.
    @Test mutating func quickQuestionsAreTheirOwn() {
        #expect(!take("a", at: 0))
        #expect(take("b", at: 8))
        #expect(take("c", at: 10))
        #expect(take("d", at: 19.9))
        #expect(!take("e", at: 21))
        #expect(!take("f", at: 22))
        #expect(take("g", at: 32))
        #expect(take("h", at: 33))
        #expect(take("i", at: 34))
        #expect(take("j", at: 35))
        #expect(!take("k", at: 36))
    }

    /// Without a moment nothing begins, and by a clock that was set back every question came quickly.
    @Test mutating func clockThatSaysNothingBeginsNothing() {
        #expect(!take("a", at: nil))
        #expect(!take("b", at: nil))
        #expect(take("c", at: 100))
        #expect(take("d", at: 50))
        #expect(!take("e", at: 40))
        #expect(take("f", at: 50))
    }
}
