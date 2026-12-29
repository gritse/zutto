//
//  TerminalUITests.swift
//  ZuttoMobileUITests
//

import XCTest

/// The menu of an open tab: a tab made beside it, a name, an icon and closing it.
@MainActor
final class TerminalUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// Also after a test that failed, which goes no further than that.
    override func tearDown() async throws {
        XCUIDevice.shared.orientation = .portrait
    }

    func testATabIsRenamedAndAnotherOpenedBesideIt() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")
        app.chooseFromMenu("Rename")

        let alert = app.alerts["Rename Tab"].awaited()

        alert.textFields.firstMatch.typeText("logs")
        alert.buttons["Rename"].tap()
        app.navigationBars["logs"].awaited()

        app.chooseFromMenu("New Tab")
        app.navigationBars["logs"].awaitGone()

        // The way back leads to the list, not to the tab before.
        app.navigationBars.buttons.firstMatch.tap()
        app.row("Storefront").awaited().tap()
        app.buttons["logs"].awaited()
    }

    /// The keyboard would move the terminal, and the text under the finger with it.
    func testTextIsMarkedWithoutTheKeyboardWhichATapBrings() {
        let app = XCUIApplication.launched()

        app.openTab("claude", of: "Storefront")

        let terminal = app.textViews["Terminal"].awaited()
        let word = terminal.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 100, dy: 100))

        word.press(forDuration: 1.2)
        app.menuItems["Select"].awaited()
        XCTAssertFalse(app.keyboards.firstMatch.exists)

        app.menuItems["Select"].tap()
        app.menuItems["Copy"].awaited()
        XCTAssertFalse(app.keyboards.firstMatch.exists)

        word.withOffset(CGVector(dx: 0, dy: 200)).tap()
        app.keyboards.firstMatch.awaited()
    }

    func testClosingATabAsksOnlyWhileAProgramRuns() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")
        app.chooseFromMenu("Close Tab")
        app.row("Storefront").awaited()

        app.openTab("npm run dev", of: "Storefront")
        app.chooseFromMenu("Close Tab")
        app.staticTexts["Close “npm run dev”?"].awaited()
        app.buttons["Close"].firstMatch.tap()
        app.row("Storefront").awaited()
    }

    func testTheCardsOpenMakeAndCloseTabs() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")
        app.buttons["Tabs"].awaited().tap()
        app.navigationBars["Storefront"].awaited()

        // Back to the tab before.
        app.buttons["Done"].awaited().tap()
        app.navigationBars["zsh"].awaited()

        // To another one.
        app.buttons["Tabs"].awaited().tap()
        app.card("npm run dev").awaited().tap()
        app.navigationBars["npm run dev"].awaited()

        // The one behind the cards closes: its neighbour takes its place.
        app.buttons["Tabs"].awaited().tap()
        app.buttons["Close npm run dev"].awaited().tap()
        app.staticTexts["Close “npm run dev”?"].awaited()
        app.buttons["Close"].firstMatch.tap()
        app.card("npm run dev").awaitGone()
        app.buttons["Done"].tap()
        app.navigationBars["zsh"].awaited()

        app.buttons["Tabs"].awaited().tap()
        app.buttons["New Tab"].awaited().tap()
        app.buttons["Tabs"].awaited()
        XCTAssertFalse(app.navigationBars["zsh"].exists)
    }

    /// A card without a picture has the program's logo in its middle, too, and its name was said twice.
    func testWhatStandsOnACardIsSaidOnce() {
        let app = XCUIApplication.launched()

        // The other one's terminal was never shown, so there is no picture of it.
        app.openTab("npm run dev", of: "Storefront")
        app.buttons["Tabs"].awaited().tap()

        let said = app.card("claude").awaited().label

        XCTAssertEqual(said.components(separatedBy: "Claude Code").count, 2, said)
        XCTAssertTrue(said.contains("claude"), said)
    }

    /// The card was moved out of sight, and an empty place was left.
    func testACardWhoseMachineRefusesToCloseItComesBack() {
        let app = XCUIApplication.launched(on: "refusing")

        app.openTab("zsh", of: "Storefront")
        app.buttons["Tabs"].awaited().tap()

        let close = app.buttons["Close zsh"].awaited()
        let place = close.frame

        app.card("zsh").awaited().swipeLeft()
        app.alerts["Not Done"].awaited().buttons.firstMatch.tap()

        let isBack = expectation(for: NSPredicate { _, _ in
            MainActor.assumeIsolated { app.buttons["Close zsh"].frame == place && app.buttons["Close zsh"].isHittable }
        }, evaluatedWith: nil)

        wait(for: [isBack], timeout: 10)
    }

    /// The question leaves the keyboard where it is.
    func testNoLetterReachesTheMessageBehindTheQuestionBeforeClosing() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")
        app.textViews["Terminal"].awaited().tap()
        app.buttons["Write a Message"].awaited().tap()

        let message = app.textViews["Message"].awaited()

        message.typeText("make")
        app.chooseFromMenu("Close Tab")
        app.staticTexts["The message you did not send goes too."].awaited()
        app.typeText("two\n")
        app.staticTexts["The message you did not send goes too."].awaited()

        // The question hangs below the menu.
        app.cancelQuestion(at: 0.4)
        app.staticTexts["The message you did not send goes too."].awaitGone()
        app.typeText("three")
        XCTAssertEqual((message.awaited().value as? String)?.lowercased(), "makethree")
    }

    /// A shell closes without a word, but not with what was written for it.
    func testATabWithAMessageThatWasNotSentIsClosedAfterAQuestion() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")
        app.textViews["Terminal"].awaited().tap()
        app.buttons["Write a Message"].awaited().tap()
        app.textViews["Message"].awaited().typeText("make")

        app.chooseFromMenu("Close Tab")
        app.staticTexts["The message you did not send goes too."].awaited()

        // The question hangs below the menu.
        app.cancelQuestion(at: 0.4)
        XCTAssertEqual((app.textViews["Message"].awaited().value as? String)?.lowercased(), "make")

        app.chooseFromMenu("Close Tab")
        app.buttons["Close"].firstMatch.awaited().tap()
        app.navigationBars["zsh"].awaitGone()
    }

    /// For all tabs, until the menu puts it back.
    func testAPinchMakesTheTextLargerAndTheMenuPutsItBack() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")
        app.textViews["Terminal"].awaited()
        app.buttons["More"].awaited().tap()
        app.buttons["Rename"].awaited()
        XCTAssertFalse(app.buttons["Default Text Size"].exists)
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.9)).tap()
        app.buttons["Rename"].awaitGone()

        app.textViews["Terminal"].pinch(withScale: 1.6, velocity: 1)

        app.navigationBars.buttons.firstMatch.tap()
        app.openTab("claude", of: "Storefront")
        app.chooseFromMenu("Default Text Size")

        app.buttons["More"].awaited().tap()
        app.buttons["Rename"].awaited()
        XCTAssertFalse(app.buttons["Default Text Size"].exists)
    }

    func testACardIsClosedByASwipe() {
        let app = XCUIApplication.launched()

        app.openTab("claude", of: "Storefront")
        app.buttons["Tabs"].awaited().tap()

        // To the right nothing happens, neither to a card nor beside them: no way back to
        // the list, as from a terminal.
        app.card("zsh").awaited().swipeRight()
        app.navigationBars["Storefront"].swipeRight()
        app.card("zsh").awaited()

        // A program runs there: it is asked first, and the card stays.
        app.card("npm run dev").awaited().swipeLeft()
        app.staticTexts["Close “npm run dev”?"].awaited()
        app.buttons["Close"].firstMatch.tap()
        app.card("npm run dev").awaitGone()

        app.card("zsh").awaited().swipeLeft()
        app.card("zsh").awaitGone()
        app.buttons["Close claude"].awaited()
    }

    func testASwipeOnTheTitleLeadsToTheTabBesideIt() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")

        app.title("zsh").swipeRight()
        app.navigationBars["npm run dev"].awaited()

        app.title("npm run dev").swipeLeft()
        app.navigationBars["zsh"].awaited()

        // The last one: a quick swipe that goes too far makes no tab, a long one does.
        app.title("zsh").swipeLeft()
        app.navigationBars["zsh"].awaited()

        app.dragTitle("zsh", from: 0.95, to: 0.02)
        app.navigationBars["zsh"].awaitGone()

        // The one before it is the one it was made from.
        app.navigationBars.staticTexts.firstMatch.swipeRight()
        app.navigationBars["zsh"].awaited()
    }

    func testTheRowOfKeysComesAndGoesWithTheKeyboard() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")
        XCTAssertFalse(app.buttons["Escape"].exists)

        app.textViews["Terminal"].awaited().tap()

        let control = app.buttons["Control"].awaited()

        // In sight as the row comes, on the narrowest iPhone too. Those behind Option may not
        // be, and a tap on one scrolls the row.
        XCTAssertTrue(app.buttons["Control C"].isHittable)

        // Held for one key, whichever it is.
        control.tap()
        XCTAssertTrue(control.isSelected)

        app.buttons["Escape"].tap()
        XCTAssertFalse(control.isSelected)

        // The rest of the keys is behind the edge.
        app.buttons["Escape"].swipeLeft()
        app.buttons["Tilde"].awaited().tap()

        app.buttons["Hide Keyboard"].tap()
        app.buttons["Hide Keyboard"].awaitGone()
    }

    /// The first tab beside the only one of its workspace: the title has another beside it from then on.
    func testASwipeMakesASecondTabAndLeadsBack() {
        let app = XCUIApplication.launched(on: "quiet")

        app.row("Notes").awaited().tap()
        app.navigationBars["zsh"].awaited()

        app.dragTitle("zsh", from: 0.95, to: 0.02)
        app.navigationBars["zsh"].awaitGone()

        let made = app.navigationBars.firstMatch.identifier

        XCTAssertTrue(app.title(made).awaited().isHittable)

        app.dragTitle(made, to: 0.98)
        app.navigationBars["zsh"].awaited()
        XCTAssertTrue(app.title("zsh").awaited().isHittable)
    }

    func testAMessageIsWrittenKeptAndSent() {
        let app = XCUIApplication.launched()

        app.openTab("claude", of: "Storefront")
        app.textViews["Terminal"].awaited().tap()
        app.buttons["Write a Message"].awaited().tap()

        let message = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == 'Message' AND elementType IN %@", [XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue]))
            .firstMatch
        let send = app.buttons["Send"]

        XCTAssertFalse(send.isEnabled)

        // The field has the keyboard as it comes.
        message.awaited().typeText("run the tests")
        XCTAssertTrue(send.isEnabled)

        // Back to the keys and here again: it is still written.
        app.buttons["Show Keys"].tap()
        app.buttons["Escape"].awaited()
        app.buttons["Write a Message"].tap()
        XCTAssertTrue((message.awaited().value as? String)?.lowercased().contains("run the tests") == true)

        // It grows with its lines, up from where it was, and the terminal keeps its size.
        // Typed into by a test, the field is without the keyboard on the screen: something
        // is typed before anything is measured.
        message.typeText(" now")

        let terminal = app.textViews["Terminal"].frame
        let line = message.frame

        message.typeText("\nand the others\nthen stop")
        XCTAssertGreaterThan(message.frame.height, line.height * 2)
        XCTAssertEqual(message.frame.maxY, line.maxY, accuracy: 2)
        XCTAssertEqual(app.textViews["Terminal"].frame, terminal)

        send.tap()
        XCTAssertFalse(send.isEnabled)
        XCTAssertEqual(message.frame.height, line.height, accuracy: 2)
    }

    /// The keyboard lay over the cards, and went on writing into the field behind them.
    func testTheCardsPutTheKeyboardOfTheMessageAway() {
        let app = XCUIApplication.launched()

        app.openTab("claude", of: "Storefront")
        app.textViews["Terminal"].awaited().tap()
        app.buttons["Write a Message"].awaited().tap()
        app.keyboards.firstMatch.awaited()

        app.buttons["Tabs"].tap()
        app.keyboards.firstMatch.awaitGone()
        XCTAssertTrue(app.buttons["New Tab"].awaited().isHittable)

        // The field is there again, and what was written in it.
        app.buttons["Done"].tap()
        app.textViews["Message"].awaited().tap()
        app.textViews["Message"].typeText("run the tests")
        app.buttons["Tabs"].tap()
        app.navigationBars["Storefront"].awaited()
        app.buttons["Done"].awaited().tap()
        XCTAssertTrue((app.textViews["Message"].awaited().value as? String)?.lowercased().contains("run the tests") == true)

        // A tap on the terminal is for typing there, once it is out of its card.
        app.buttons["Tabs"].awaited()
        app.textViews["Terminal"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        app.buttons["Escape"].awaited()
        app.textViews["Message"].awaitGone()
    }

    /// The keyboard goes along with a swipe, which closed the field that was open there.
    func testAMessageStaysInSightWhenItsTabIsSwipedBackTo() {
        let app = XCUIApplication.launched()

        app.openTab("claude", of: "Storefront")
        app.textViews["Terminal"].awaited().tap()
        app.buttons["Write a Message"].awaited().tap()
        app.textViews["Message"].awaited().typeText("run the tests")

        app.dragTitle("claude", to: 0.05)
        app.navigationBars["npm run dev"].awaited()
        app.textViews["Terminal"].awaited().tap()
        app.buttons["Escape"].awaited()

        app.dragTitle("npm run dev", to: 0.95)
        app.navigationBars["claude"].awaited()

        // Whose keyboard it is, is settled once the terminal is painted.
        app.buttons["Show Keys"].awaited()
        XCTAssertFalse(app.buttons["Escape"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Send"].isEnabled)

        app.textViews["Message"].typeText(" now")
        XCTAssertTrue((app.textViews["Message"].value as? String)?.lowercased().contains("run the tests now") == true)
    }

    /// Turned, with the keyboard up, the notice has no room over the field for a message: its button is in the field, in the
    /// place of Send, which comes back under the finger. A second quick tap sends nothing.
    func testATabThatEndedIsStartedAgainFromTheFieldAndItsMessageStays() {
        let app = XCUIApplication.launched(on: "messageInEndedTab")
        let message = app.textViews["Message"]

        app.row("Old site").awaited().tap()
        XCUIDevice.shared.orientation = .landscapeLeft
        message.awaited().tap()

        // What is not seen of the notice is said before the words of its button.
        let again = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ended' AND label ENDSWITH 'Start Again'")).firstMatch

        again.awaited()
        XCTAssertTrue(again.isHittable)
        XCTAssertFalse(app.buttons["Send"].exists)

        again.doubleTap()

        app.buttons["Send"].awaited()
        again.awaitGone()
        XCTAssertTrue(app.buttons["Send"].wait(for: \.isEnabled, toEqual: true, timeout: 10))
        XCTAssertEqual(message.value as? String, "run the tests")

        // Send is what it was, once the finger had the time to see it: half a second after it can be used.
        sleep(1)
        app.buttons["Send"].tap()
        XCTAssertTrue(app.buttons["Send"].wait(for: \.isEnabled, toEqual: false, timeout: 10))
        XCTAssertNotEqual(message.value as? String, "run the tests")
    }

    /// Nothing is chosen here: the photos and files are the phone's own.
    func testTheWaysToAPictureAreOffered() {
        let app = XCUIApplication.launched()

        app.openTab("claude", of: "Storefront")
        app.textViews["Terminal"].awaited().tap()
        app.buttons["Write a Message"].awaited().tap()
        app.buttons["Add to Message"].awaited().tap()

        app.buttons["Photo Library"].awaited()
        XCTAssertTrue(app.buttons["Add Files"].exists)
        XCTAssertFalse(app.buttons["Add"].isEnabled)

        app.buttons["Cancel"].tap()
        app.buttons["Send"].awaited()
        XCTAssertFalse(app.buttons["Send"].isEnabled)
    }

    func testTheIconOfTheWorkspaceIsChosen() {
        let app = XCUIApplication.launched()

        app.openTab("zsh", of: "Storefront")
        app.chooseFromMenu("Change Icon")
        app.navigationBars["Icon"].awaited().buttons["Default"].tap()
        app.navigationBars["Icon"].awaitGone()
        app.navigationBars["zsh"].awaited()
    }
}
