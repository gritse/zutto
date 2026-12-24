//
//  SentenceTests.swift
//  ZuttoEngineTests
//

import Foundation
import Testing
import ZuttoEngine

/// The engine's sentences come out of its own string catalog, whose keys are the
/// English sentences.
struct SentenceTests {
    @Test func aTroublesSentenceIsTheCatalogs() {
        #expect(String(localized: Trouble(.offline).explanation) == "This iPhone is offline.")
    }

    @Test func everyKindOfTroubleHasASentenceOfItsOwn() {
        let sentences = Trouble.Kind.allCases.map { String(localized: Trouble($0).explanation) }

        #expect(Set(sentences).count == Trouble.Kind.allCases.count)
        #expect(sentences.allSatisfy { $0.hasSuffix(".") })
    }

    @Test func aLoginThatGotNoAnswerIsWordedByItsStage() {
        let reaching = String(localized: Trouble(.noAnswer).explanation)
        let login = String(localized: Trouble(.noAnswer, at: .login).explanation)

        #expect(reaching == "The machine does not answer.")
        #expect(login == "The machine answered and did not finish the login in time.")
    }

    @Test func anEmptyFieldHasNoSentence() {
        #expect(MachineDraft.Problem.missing.explanation == nil)
        #expect(MachineDraft.Problem.notAPort.explanation.map { String(localized: $0) } == "A port is a number from 1 to 65535.")
    }
}
