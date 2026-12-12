//
//  ClipboardReducerTests.swift
//  ZuttoTests
//

import Testing
@testable import Zutto

/// What a program's clipboard read or write comes to: the settings, what the person
/// allowed the tab, whether the tab is shown, and the sheet's answers.
struct ClipboardReducerTests {
    private static let tab = tabID(2, 1)
    private static let asker = TerminalForeground.program(42)

    private static func context(read: ClipboardAccess = .ask, write: ClipboardAccess = .allow, shown: Bool = true) -> ClipboardContext {
        ClipboardContext(read: read, write: write, isShown: shown)
    }

    private static func read(_ selection: String = "c") -> ClipboardAction {
        .asked(tab, .read(selection: selection), asker: asker)
    }

    private static func write(_ text: String) -> ClipboardAction {
        .asked(tab, .write(text), asker: asker)
    }

    /// The reader of a read answered at once, or after a wait.
    private static func reader(_ selection: String = "c", waited: Bool) -> ClipboardReader {
        ClipboardReader(tab: tab, selection: selection, asker: asker, checksFirst: waited)
    }

    /// A tab whose read of number 1 was looked at and shows `text`.
    private static func readShown(_ text: String = "secret", selection: String = "c") -> TabClipboard {
        var state = TabClipboard()

        _ = clipboardReduce(state: &state, action: read(selection), context: context())
        _ = clipboardReduce(state: &state, action: .looked(tab, number: 1, text: text, isConcealed: false), context: context())

        return state
    }

    // MARK: Asked

    @Test(arguments: [
        (ClipboardAccess.allow, false, [ClipboardEffect.answer(reader(waited: false))]),
        (.deny, false, [.refuse(reader(waited: false))]),
        (.ask, true, [.answer(reader(waited: false))]),
    ])
    func readThatIsNotAskedIsDecidedAtOnce(access: ClipboardAccess, allowed: Bool, effects: [ClipboardEffect]) {
        var state = TabClipboard(allowed: allowed ? [.read] : [])

        #expect(clipboardReduce(state: &state, action: Self.read(), context: Self.context(read: access)) == effects)
        #expect(!state.isWaiting)
    }

    @Test func denyInTheSettingsWinsOverWhatTheTabWasAllowed() {
        var state = TabClipboard(allowed: [.read, .write])

        #expect(clipboardReduce(state: &state, action: Self.read(), context: Self.context(read: .deny)) == [.refuse(Self.reader(waited: false))])
        #expect(clipboardReduce(state: &state, action: Self.write("hi"), context: Self.context(write: .deny)).isEmpty)
    }

    @Test func replyNamesTheSelectionTheProgramAskedFor() {
        var state = TabClipboard()

        #expect(clipboardReduce(state: &state, action: Self.read("p"), context: Self.context(read: .allow)) == [.answer(Self.reader("p", waited: false))])
    }

    @Test(arguments: [
        (ClipboardAccess.allow, false, [ClipboardEffect.write("hi")]),
        (.deny, false, []),
        (.ask, true, [.write("hi")]),
    ])
    func writeThatIsNotAskedIsDecidedAtOnce(access: ClipboardAccess, allowed: Bool, effects: [ClipboardEffect]) {
        var state = TabClipboard(allowed: allowed ? [.write] : [])

        #expect(clipboardReduce(state: &state, action: Self.write("hi"), context: Self.context(write: access)) == effects)
        #expect(!state.isWaiting)
    }

    @Test func readInAShownTabWaitsAndTheClipboardIsLookedAtWithNoAttentionYet() {
        var state = TabClipboard()

        let effects = clipboardReduce(state: &state, action: Self.read(), context: Self.context())

        #expect(effects == [.look(Self.tab, number: 1)])
        #expect(state.waiting[.read] == ClipboardQuestion(number: 1, kind: .read, isLookedFor: true, asker: Self.asker))
        #expect(!state.asksForAttention)
    }

    @Test func readInAHiddenTabWaitsUnlookedAndAsksForAttention() {
        var state = TabClipboard()

        let effects = clipboardReduce(state: &state, action: Self.read(), context: Self.context(shown: false))

        #expect(effects.isEmpty)
        #expect(state.waiting[.read] == ClipboardQuestion(number: 1, kind: .read, asker: Self.asker, asksForAttention: true))
        #expect(state.asksForAttention)
    }

    @Test func writeThatAsksWaitsWithItsText() {
        var state = TabClipboard()

        let effects = clipboardReduce(state: &state, action: Self.write("hi"), context: Self.context(write: .ask))

        #expect(effects.isEmpty)
        #expect(state.questionToShow == ClipboardQuestion(number: 1, kind: .write, text: "hi", asksForAttention: true))
    }

    /// A program that asks again and again gets one sheet and one reply, for its
    /// latest read: the sheet keeps its number and what it shows.
    @Test func readThatComesWhileOneWaitsJoinsIt() {
        var state = Self.readShown("secret")

        let effects = clipboardReduce(state: &state, action: Self.read("p"), context: Self.context())

        #expect(effects.isEmpty)
        #expect(state.questionToShow?.number == 1)
        #expect(state.questionToShow?.text == "secret")
        #expect(state.questionToShow?.selection == "p")
        #expect(state.asked == 1)
    }

    @Test func allowingReadsAllowsNoWrites() {
        var state = TabClipboard(allowed: [.read])

        let effects = clipboardReduce(state: &state, action: Self.write("hi"), context: Self.context(write: .ask))

        #expect(effects.isEmpty)
        #expect(state.waiting[.write]?.text == "hi")
    }

    // MARK: Looked

    @Test func textLookedAtIsWhatTheSheetShowsAndTheTabAsksForAttentionThen() {
        let state = Self.readShown("secret")

        #expect(state.questionToShow == ClipboardQuestion(number: 1, kind: .read, text: "secret", asker: Self.asker, asksForAttention: true))
    }

    @Test func passwordIsMarkedConcealed() {
        var state = TabClipboard()

        _ = clipboardReduce(state: &state, action: Self.read(), context: Self.context())
        _ = clipboardReduce(state: &state, action: .looked(Self.tab, number: 1, text: "hunter2", isConcealed: true), context: Self.context())

        #expect(state.questionToShow?.isConcealed == true)
    }

    @Test(arguments: [nil, ""] as [String?])
    func clipboardWithoutTextRefusesTheReadWithNoSheetAndNoAttention(text: String?) {
        var state = TabClipboard()

        _ = clipboardReduce(state: &state, action: Self.read(), context: Self.context())

        let effects = clipboardReduce(state: &state, action: .looked(Self.tab, number: 1, text: text, isConcealed: false), context: Self.context())

        #expect(effects == [.refuse(Self.reader(waited: true))])
        #expect(!state.isWaiting)
        #expect(!state.asksForAttention)
    }

    @Test func lookForATabNoLongerShownIsDropped() {
        var state = TabClipboard()

        _ = clipboardReduce(state: &state, action: Self.read(), context: Self.context())

        let before = state
        let effects = clipboardReduce(state: &state, action: .looked(Self.tab, number: 1, text: "secret", isConcealed: false), context: Self.context(shown: false))

        #expect(effects.isEmpty)
        #expect(state == before)
    }

    // MARK: Answered

    @Test func allowedReadSendsWhatTheSheetShowedOnceTheProgramStillReads() {
        var state = Self.readShown("secret", selection: "p")

        let effects = clipboardReduce(state: &state, action: .answered(Self.tab, number: 1, .allow), context: Self.context())

        #expect(effects == [.reply(Self.reader("p", waited: true), "secret"), .focus(Self.tab)])
        #expect(state == TabClipboard(asked: 1))
    }

    @Test func readAllowedForTheTabIsNotAskedAgain() {
        var state = Self.readShown()

        _ = clipboardReduce(state: &state, action: .answered(Self.tab, number: 1, .allowForTab), context: Self.context())

        #expect(state.allowed == [.read])
        #expect(clipboardReduce(state: &state, action: Self.read(), context: Self.context()) == [.answer(Self.reader(waited: false))])
    }

    /// After a Deny the tab's reads are refused without asking for a while, so that a
    /// program that asks again and again does not hold the window.
    @Test func deniedReadIsRefusedAndTheTabsReadsAreRefusedQuietlyForAWhile() {
        var state = Self.readShown()

        let effects = clipboardReduce(state: &state, action: .answered(Self.tab, number: 1, .deny), context: Self.context())

        #expect(effects == [.refuse(Self.reader(waited: true)), .focus(Self.tab), .endRefusing(Self.tab, number: 1)])
        #expect(clipboardReduce(state: &state, action: Self.read(), context: Self.context()) == [.refuse(Self.reader(waited: false))])
        #expect(!state.isWaiting)

        _ = clipboardReduce(state: &state, action: .refusingEnded(Self.tab, number: 1), context: Self.context())

        #expect(clipboardReduce(state: &state, action: Self.read(), context: Self.context()) == [.look(Self.tab, number: 2)])
    }

    @Test(arguments: [
        (ClipboardAnswer.deny, [ClipboardEffect.focus(tab)], Set<ClipboardKind>()),
        (.allow, [.write("hi"), .focus(tab)], Set<ClipboardKind>()),
        (.allowForTab, [.write("hi"), .focus(tab)], Set<ClipboardKind>([.write])),
    ])
    func answeredWriteWritesWhatTheSheetShowed(answer: ClipboardAnswer, effects: [ClipboardEffect], allowed: Set<ClipboardKind>) {
        var state = TabClipboard()

        _ = clipboardReduce(state: &state, action: Self.write("hi"), context: Self.context(write: .ask))

        #expect(clipboardReduce(state: &state, action: .answered(Self.tab, number: 1, answer), context: Self.context()) == effects)
        #expect(state == TabClipboard(allowed: allowed, asked: 1))
    }

    @Test func answerToAnotherNumberDecidesNothing() {
        var state = Self.readShown()
        let before = state

        #expect(clipboardReduce(state: &state, action: .answered(Self.tab, number: 7, .allow), context: Self.context()).isEmpty)
        #expect(state == before)
    }

    // MARK: What the window does to a tab's questions

    @Test func hiddenTabsReadForgetsItsTextAndIsLookedAtAgainWhenShown() {
        var state = Self.readShown()

        state.hidden()

        #expect(state.questionToShow == nil)
        #expect(state.asksForAttention)
        #expect(state.shown(Self.tab) == [.look(Self.tab, number: 1)])
        #expect(state.shown(Self.tab).isEmpty)
    }

    @Test func droppedQuestionsRefuseAWaitingReadAndKeepTheAllowance() {
        var state = Self.readShown()

        state.allowed = [.write]
        _ = clipboardReduce(state: &state, action: Self.write("hi"), context: Self.context(write: .ask))

        #expect(state.dropQuestions(Self.tab) == [.refuse(Self.reader(waited: true))])
        #expect(!state.isWaiting)
        #expect(state.allowed == [.write])
    }

    @Test func shellThatEndsTakesTheAllowanceAndTheQuietWithIt() {
        var state = Self.readShown()

        state.allowed = [.read, .write]
        state.refusingReads = 3

        #expect(state.shellEnded(Self.tab) == [.refuse(Self.reader(waited: true))])
        #expect(state == TabClipboard(asked: 1))
    }

    @Test(arguments: [
        (ClipboardAccess.allow, ClipboardAccess.deny, [ClipboardEffect.reply(reader(waited: true), "secret")]),
        (.deny, .allow, [.refuse(reader(waited: true)), .write("hi")]),
    ])
    func settingsReadAgainDecideWhatWaits(read: ClipboardAccess, write: ClipboardAccess, effects: [ClipboardEffect]) {
        var state = Self.readShown("secret")

        _ = clipboardReduce(state: &state, action: Self.write("hi"), context: Self.context(write: .ask))

        #expect(state.decideAgain(Self.tab, by: Self.context(read: read, write: write)) == effects)
        #expect(!state.isWaiting)
    }

    @Test func settingThatTurnsDenyTakesTheAllowance() {
        var state = TabClipboard(allowed: [.read, .write])

        _ = state.decideAgain(Self.tab, by: Self.context(read: .deny))

        #expect(state.allowed == [.write])
    }

    @Test func readAllowedBySettingsBeforeItWasLookedAtReadsTheClipboardNow() {
        var state = TabClipboard()

        _ = clipboardReduce(state: &state, action: Self.read(), context: Self.context(shown: false))

        #expect(state.decideAgain(Self.tab, by: Self.context(read: .allow)) == [.answer(Self.reader(waited: true))])
    }
}
