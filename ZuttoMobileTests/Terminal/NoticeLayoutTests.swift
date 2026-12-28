//
//  NoticeLayoutTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
@testable import ZuttoMobile

/// How much of a notice is shown where a message in its field leaves little room: its button always is.
@MainActor
struct NoticeLayoutTests {
    private static let heights = NoticeLayout.Heights(whole: 200, beside: 80, shortened: 160, tight: 130, titleAndButton: 100)

    @Test(arguments: [
        (1000.0, NoticeLayout.Arrangement.whole),
        (200, .whole),
        (199, .beside),
        (80, .beside),
        (79, .button),
    ])
    func theBestThatFitsIsTaken(room: Double, arrangement: NoticeLayout.Arrangement) {
        #expect(NoticeLayout.arrangement(in: room, Self.heights) == arrangement)
    }

    /// With the largest text title and button have no room beside each other.
    @Test(arguments: [
        (200.0, NoticeLayout.Arrangement.whole),
        (199, .shortened),
        (159, .tight),
        (129, .titleAndButton),
        (99, .button),
        (0, .button),
    ])
    func theTextGoesFirstWhereNothingFitsBesideIt(room: Double, arrangement: NoticeLayout.Arrangement) {
        var heights = Self.heights

        heights.beside = nil
        #expect(NoticeLayout.arrangement(in: room, heights) == arrangement)
    }

    @Test func aTextOfWhichLittleIsLeftIsNotShown() {
        #expect(NoticeLayout.saysEnough(400, of: 300))
        #expect(NoticeLayout.saysEnough(150, of: 300))
        #expect(!NoticeLayout.saysEnough(149, of: 300))
        #expect(!NoticeLayout.saysEnough(400, of: 0))
    }

    /// It stays in the middle as long as the field does not reach it.
    @Test func aNoticeMovesOnlyOutOfTheFieldsWay() {
        #expect(NoticePlace.middle(of: 200, in: 600, covered: 0) == 300)
        #expect(NoticePlace.middle(of: 200, in: 600, covered: 200) == 300)
        #expect(NoticePlace.middle(of: 200, in: 600, covered: 260) == 240)
    }

    /// A button of 34 needs 24 of its notice and 16 around that.
    @Test func theFieldTakesTheButtonOnlyWhereItHasNoRoom() {
        #expect(!NoticePlace.isFull(for: 34, in: 200, covered: 126))
        #expect(NoticePlace.isFull(for: 34, in: 200, covered: 127))
        #expect(NoticePlace.isFull(for: 34, in: 200, covered: 260))
        // Nothing is measured yet.
        #expect(!NoticePlace.isFull(for: 0, in: 200, covered: 260))
        #expect(!NoticePlace.isFull(for: 34, in: 0, covered: 0))
    }

    /// Turned, with the keyboard up: a message of one line leaves 40, one with pictures nothing.
    @Test func theTitleIsShownWhereTheStripUnderTheBarIsFree() {
        #expect(NoticePlace.hasRoom(for: 36.4, in: 44, covered: 4))
        #expect(!NoticePlace.hasRoom(for: 36.4, in: 44, covered: 8))
        #expect(!NoticePlace.hasRoom(for: 36.4, in: 44, covered: 150))
    }

    @Test func theTitleStandsBetweenTheBarsButtonsAndTheField() {
        // 10 to the buttons and 20 to the terminal's top, 30 to the field.
        #expect(NoticePlace.titleTop(for: 30, in: 84, covered: 4) == 20)
        #expect(NoticePlace.titleTop(for: 36.4, in: 44, covered: 4) == 0)
    }

    @Test func theTitleStandsUnderTheNameAndInsideTheTerminal() {
        #expect(NoticePlace.titleShift(by: -30, title: 80, in: 750) == -30)
        #expect(NoticePlace.titleShift(by: 23, title: 80, in: 750) == 23)
        #expect(NoticePlace.titleShift(by: -137, title: 600, in: 750) == -75)
        #expect(NoticePlace.titleShift(by: -137, title: 800, in: 750) == 0)
    }

    @Test func theNameIsWhereItIsOnceTheSwipeIsOver() {
        let place = NamePlace()

        #expect(place.middle == nil && place.shift == 0)
        place.screen = 437

        place.name(of: 0, isAt: 400, shown: 0, isMoving: false)
        #expect(place.middle == 400)

        // The names of both tabs move, and the page goes its own way.
        place.name(of: 0, isAt: 200, shown: 0, isMoving: true)
        place.name(of: 1, isAt: 420, shown: 0, isMoving: true)
        #expect(place.middle == 400)

        place.settle(on: 1)
        #expect(place.middle == 420 && place.shift == -17)
    }

    @Test func whatIsNotSeenIsReadBeforeTheButton() {
        #expect(NoticeButton.spoken(["Ended", "The shell ended."], before: "Start Again") == "Ended, The shell ended., Start Again")
        #expect(NoticeButton.spoken([], before: "Start Again") == "Start Again")
        #expect(NoticeButton.spoken(["This Zutto is newer."], after: "Not Connected") == "Not Connected, This Zutto is newer.")
    }
}
