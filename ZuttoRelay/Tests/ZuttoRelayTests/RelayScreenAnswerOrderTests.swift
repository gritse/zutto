//
//  RelayScreenAnswerOrderTests.swift
//  ZuttoTests
//

import SwiftTerm
import Testing
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

/// The program gets its answers in the order it asked, whichever terminal gives them.
/// Escape sequences are written with `\u{1B}` for `ESC`.
struct RelayScreenAnswerOrderTests {
    /// A kitty graphics query, as programs send it to learn whether images work.
    private static let imageQuery = "\u{1B}_Gi=31,s=1,v=1,a=q,t=d,f=24;AAAA\u{1B}\\"
    private static let imageAnswer = "\u{1B}_Gi=31;OK\u{1B}\\"

    /// Primary device attributes, which programs ask after a query to tell that the
    /// query was not answered.
    private static let attributes = "\u{1B}[c"
    private static let attributesAnswer = "\u{1B}[?65;4;1;2;6;21;22;17;28c"

    /// What the window gets where a question was answered: `ST`, which does nothing.
    private static let kept = "\u{1B}\\"

    private let start = ContinuousClock.now

    private func read(
        _ text: String,
        on screen: RelayScreen,
        after delay: Duration = .zero
    ) -> (window: String, answers: String) {
        let (window, answers) = screen.read(Array(text.utf8)[...], at: start + delay)

        return (String(decoding: window, as: UTF8.self), String(decoding: answers, as: UTF8.self))
    }

    @Test func questionAfterAnImageQueryGoesOnToTheWindowWhichAnswersBothInOrder() {
        let screen = RelayScreen()
        let window = ViewlessTerminal()

        let read = read(Self.imageQuery + Self.attributes, on: screen)

        #expect(read.window == Self.imageQuery + Self.attributes)
        #expect(read.answers.isEmpty)
        #expect(window.feed(read.window) == Self.imageAnswer + Self.attributesAnswer)
    }

    @Test func questionThatComesInALaterReadGoesOnToTheWindowWhileItMayOweAnAnswer() {
        let screen = RelayScreen()

        _ = read(Self.imageQuery, on: screen)

        let soon = read(Self.attributes, on: screen, after: .milliseconds(900))

        #expect(soon.window == Self.attributes)
        #expect(soon.answers.isEmpty)
    }

    /// A window that never answers leaves the question unanswered for that while, as
    /// it does the query, and no longer.
    @Test func questionIsAnsweredHereOnceTheWindowCannotOweAnAnswerAnyMore() {
        let screen = RelayScreen()

        _ = read(Self.imageQuery, on: screen)
        _ = read(Self.attributes, on: screen, after: .milliseconds(500))

        let late = read(Self.attributes, on: screen, after: .milliseconds(1500))

        #expect(late.window == Self.kept)
        #expect(late.answers == Self.attributesAnswer)
    }

    @Test func questionAloneIsAnsweredHereAtOnce() {
        let (window, answers) = read(Self.attributes, on: RelayScreen())

        #expect(window == Self.kept)
        #expect(answers == Self.attributesAnswer)
    }

    /// An image the program asked not to be answered about owes nothing.
    @Test func questionAfterAnImageThatIsNotAnsweredIsAnsweredHere() {
        let image = "\u{1B}_Gi=31,s=1,v=1,a=T,q=2,t=d,f=24;AAAA\u{1B}\\"

        let (window, answers) = read(image + Self.attributes, on: RelayScreen())

        #expect(window == image + Self.kept)
        #expect(answers == Self.attributesAnswer)
    }

    @Test(arguments: [
        // Tertiary device attributes, which SwiftTerm does not answer and the window
        // may.
        "\u{1B}[=c",

        // DECID, which is no question to the splitter, and which a terminal answers.
        "\u{1B}Z",
    ])
    func questionAfterOneTheWindowAnswersGoesOnToTheWindow(first: String) {
        let (window, answers) = read(first + Self.attributes, on: RelayScreen())

        #expect(window == first + Self.attributes)
        #expect(answers.isEmpty)
    }

    /// Without a window's terminal this one answers everything, in order.
    @Test func headlessTerminalAnswersBothInOrderWithoutAWindow() {
        let screen = RelayScreen()

        _ = screen.detach()

        let (window, answers) = read(Self.imageQuery + Self.attributes, on: screen)

        #expect(window.isEmpty)
        #expect(answers == Self.imageAnswer + Self.attributesAnswer)
    }

    /// A window's terminal that was attached since owes nothing: what the last one
    /// owed went with it.
    @Test func questionIsAnsweredHereAgainOnceAnotherWindowsTerminalIsAttached() {
        let screen = RelayScreen()

        _ = read(Self.imageQuery, on: screen)
        _ = screen.detach()
        _ = screen.attach()

        let (window, answers) = read(Self.attributes, on: screen)

        #expect(window == Self.kept)
        #expect(answers == Self.attributesAnswer)

        let again = read(Self.imageQuery + Self.attributes, on: screen)

        #expect(again.window == Self.imageQuery + Self.attributes)
        #expect(again.answers.isEmpty)
    }
}
