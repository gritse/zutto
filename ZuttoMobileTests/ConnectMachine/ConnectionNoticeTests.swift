//
//  ConnectionNoticeTests.swift
//  ZuttoMobileTests
//

import Testing
@testable import ZuttoEngine
@testable import ZuttoMobile

/// What is said of the connection to a machine that was just added.
@MainActor
struct ConnectionNoticeTests {
    @Test(arguments: [Standing.connecting(.reaching), .connecting(.agent), .updating])
    func whatIsUnderWayWaits(standing: Standing) {
        #expect(ConnectionNotice(standing).look == .waiting)
    }

    @Test func connectedMachineIsDone() {
        #expect(ConnectionNotice(.connected).look == .done)
    }

    @Test func hostKeyNobodyTrustedYetIsAQuestionAndNoProblem() {
        #expect(ConnectionNotice(.troubled(Trouble(.hostKeyUnknown))).look == .question)
        #expect(ConnectionNotice(.troubled(Trouble(.hostKeyChanged))).look == .problem)
    }

    @Test func problemSaysTheEnginesSentence() {
        let trouble = Trouble(.unknownName)

        #expect(ConnectionNotice(.troubled(trouble)).text == trouble.explanation)
    }

    @Test func nameThatIsNotFoundCanBeEditedAndTriedAgain() {
        #expect(Trouble(.unknownName).offersEditing)
        #expect(Trouble(.unknownName).offersTryAgain)
    }

    @Test func hostKeyIsAnsweredAndNotTriedAgain() {
        #expect(!Trouble(.hostKeyUnknown).offersTryAgain)
        #expect(!Trouble(.hostKeyUnknown).offersEditing)
    }

    @Test func appThatIsTooOldHasNothingToOffer() {
        #expect(!Trouble(.thisAppTooOld).offersTryAgain)
        #expect(!Trouble(.thisAppTooOld).offersEditing)
    }
}
