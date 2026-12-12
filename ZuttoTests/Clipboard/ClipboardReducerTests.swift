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

    private static func context(read: ClipboardAccess = .ask, write: ClipboardAccess = .allow, shown: Bool = true) -> ClipboardContext {
        ClipboardContext(read: read, write: write, isShown: shown)
    }

    private static func question(_ number: Int, _ kind: ClipboardKind, _ text: String? = nil, lookedFor: Bool = false) -> ClipboardQuestion {
        ClipboardQuestion(number: number, kind: kind, text: text, isLookedFor: lookedFor)
    }

    /// A tab whose read of number 1 was looked at and shows `text`.
    private static func readShown(_ text: String = "secret") -> TabClipboard {
        var state = TabClipboard()

        _ = clipboardReduce(state: &state, action: .asked(tab, .read), context: context())
        _ = clipboardReduce(state: &state, action: .looked(tab, number: 1, text: text), context: context())

        return state
    }

    // MARK: Asked

    @Test(arguments: [
        // Settings, allowed for the tab, what a read comes to.
        (ClipboardAccess.allow, false, [ClipboardEffect.answer(tab)]),
        (.deny, false, [.refuse(tab)]),
        (.ask, true, [.answer(tab)]),
        (.deny, true, [.answer(tab)]),
    ])
    func readThatIsNotAskedIsDecidedAtOnce(access: ClipboardAccess, allowed: Bool, effects: [ClipboardEffect]) {
        var state = TabClipboard(allowed: allowed ? [.read] : [])

        #expect(clipboardReduce(state: &state, action: .asked(Self.tab, .read), context: Self.context(read: access)) == effects)
        #expect(!state.isWaiting)
    }

    @Test(arguments: [
        (ClipboardAccess.allow, false, [ClipboardEffect.write("hi")]),
        (.deny, false, []),
        (.ask, true, [.write("hi")]),
    ])
    func writeThatIsNotAskedIsDecidedAtOnce(access: ClipboardAccess, allowed: Bool, effects: [ClipboardEffect]) {
        var state = TabClipboard(allowed: allowed ? [.write] : [])

        #expect(clipboardReduce(state: &state, action: .asked(Self.tab, .write("hi")), context: Self.context(write: access)) == effects)
        #expect(!state.isWaiting)
    }

    @Test func readInAShownTabWaitsAndTheClipboardIsLookedAt() {
        var state = TabClipboard()

        let effects = clipboardReduce(state: &state, action: .asked(Self.tab, .read), context: Self.context())

        #expect(effects == [.look(Self.tab, number: 1)])
        #expect(state == TabClipboard(waiting: [.read: Self.question(1, .read, lookedFor: true)], asked: 1))
    }

    @Test func readInAHiddenTabWaitsUnlooked() {
        var state = TabClipboard()

        let effects = clipboardReduce(state: &state, action: .asked(Self.tab, .read), context: Self.context(shown: false))

        #expect(effects.isEmpty)
        #expect(state == TabClipboard(waiting: [.read: Self.question(1, .read)], asked: 1))
    }

    @Test func writeThatAsksWaitsWithItsText() {
        var state = TabClipboard()

        let effects = clipboardReduce(state: &state, action: .asked(Self.tab, .write("hi")), context: Self.context(write: .ask))

        #expect(effects.isEmpty)
        #expect(state.questionToShow == Self.question(1, .write, "hi"))
    }

    @Test func newerReadTakesThePlaceOfOneThatWaitedWithoutAReplyOfItsOwn() {
        var state = Self.readShown()

        let effects = clipboardReduce(state: &state, action: .asked(Self.tab, .read), context: Self.context())

        #expect(effects == [.look(Self.tab, number: 2)])
        #expect(state.waiting == [.read: Self.question(2, .read, lookedFor: true)])
    }

    @Test func allowingReadsAllowsNoWrites() {
        var state = TabClipboard(allowed: [.read])

        let effects = clipboardReduce(state: &state, action: .asked(Self.tab, .write("hi")), context: Self.context(write: .ask))

        #expect(effects.isEmpty)
        #expect(state.waiting[.write] == Self.question(1, .write, "hi"))
    }

    // MARK: Looked

    @Test func textLookedAtIsWhatTheSheetShows() {
        let state = Self.readShown("secret")

        #expect(state.questionToShow == Self.question(1, .read, "secret"))
    }

    @Test(arguments: [nil, ""] as [String?])
    func clipboardWithoutTextRefusesTheReadWithNoSheet(text: String?) {
        var state = TabClipboard()

        _ = clipboardReduce(state: &state, action: .asked(Self.tab, .read), context: Self.context())

        let effects = clipboardReduce(state: &state, action: .looked(Self.tab, number: 1, text: text), context: Self.context())

        #expect(effects == [.refuse(Self.tab)])
        #expect(!state.isWaiting)
    }

    @Test func lookForAnOlderReadIsDropped() {
        var state = TabClipboard()

        _ = clipboardReduce(state: &state, action: .asked(Self.tab, .read), context: Self.context())
        _ = clipboardReduce(state: &state, action: .asked(Self.tab, .read), context: Self.context())

        let before = state
        let effects = clipboardReduce(state: &state, action: .looked(Self.tab, number: 1, text: "old"), context: Self.context())

        #expect(effects.isEmpty)
        #expect(state == before)
    }

    @Test func lookForATabNoLongerShownIsDropped() {
        var state = TabClipboard()

        _ = clipboardReduce(state: &state, action: .asked(Self.tab, .read), context: Self.context())

        let before = state
        let effects = clipboardReduce(state: &state, action: .looked(Self.tab, number: 1, text: "secret"), context: Self.context(shown: false))

        #expect(effects.isEmpty)
        #expect(state == before)
    }

    // MARK: Answered

    @Test(arguments: [
        (ClipboardAnswer.deny, [ClipboardEffect.refuse(tab), .focus(tab)], Set<ClipboardKind>()),
        (.allow, [.reply(tab, "secret"), .focus(tab)], Set<ClipboardKind>()),
        (.allowForTab, [.reply(tab, "secret"), .focus(tab)], Set<ClipboardKind>([.read])),
    ])
    func answeredReadSendsWhatTheSheetShowed(answer: ClipboardAnswer, effects: [ClipboardEffect], allowed: Set<ClipboardKind>) {
        var state = Self.readShown("secret")

        #expect(clipboardReduce(state: &state, action: .answered(Self.tab, number: 1, answer), context: Self.context()) == effects)
        #expect(state == TabClipboard(allowed: allowed, asked: 1))
    }

    @Test(arguments: [
        (ClipboardAnswer.deny, [ClipboardEffect.focus(tab)], Set<ClipboardKind>()),
        (.allow, [.write("hi"), .focus(tab)], Set<ClipboardKind>()),
        (.allowForTab, [.write("hi"), .focus(tab)], Set<ClipboardKind>([.write])),
    ])
    func answeredWriteWritesWhatTheSheetShowed(answer: ClipboardAnswer, effects: [ClipboardEffect], allowed: Set<ClipboardKind>) {
        var state = TabClipboard()

        _ = clipboardReduce(state: &state, action: .asked(Self.tab, .write("hi")), context: Self.context(write: .ask))

        #expect(clipboardReduce(state: &state, action: .answered(Self.tab, number: 1, answer), context: Self.context()) == effects)
        #expect(state == TabClipboard(allowed: allowed, asked: 1))
    }

    @Test func answerToAnOlderQuestionDecidesNothing() {
        var state = Self.readShown()

        _ = clipboardReduce(state: &state, action: .asked(Self.tab, .read), context: Self.context())
        _ = clipboardReduce(state: &state, action: .looked(Self.tab, number: 2, text: "newer"), context: Self.context())

        let before = state
        let effects = clipboardReduce(state: &state, action: .answered(Self.tab, number: 1, .allow), context: Self.context())

        #expect(effects.isEmpty)
        #expect(state == before)
    }

    @Test func tabAllowedForReadsIsNotAskedAgain() {
        var state = Self.readShown()

        _ = clipboardReduce(state: &state, action: .answered(Self.tab, number: 1, .allowForTab), context: Self.context())

        #expect(clipboardReduce(state: &state, action: .asked(Self.tab, .read), context: Self.context()) == [.answer(Self.tab)])
        #expect(!state.isWaiting)
    }

    // MARK: What the window does to a tab's questions

    @Test func hiddenTabsReadForgetsItsTextAndIsLookedAtAgainWhenShown() {
        var state = Self.readShown()

        state.hidden()

        #expect(state.questionToShow == nil)
        #expect(state.shown(Self.tab) == [.look(Self.tab, number: 1)])
        #expect(state.shown(Self.tab).isEmpty)
    }

    @Test func viewThatGoesRefusesAWaitingReadAndDropsAWrite() {
        var state = Self.readShown()

        _ = clipboardReduce(state: &state, action: .asked(Self.tab, .write("hi")), context: Self.context(write: .ask))

        #expect(state.viewWent(Self.tab) == [.refuse(Self.tab)])
        #expect(!state.isWaiting)
    }

    @Test func viewThatGoesWithOnlyAWriteWaitingRepliesNothing() {
        var state = TabClipboard()

        _ = clipboardReduce(state: &state, action: .asked(Self.tab, .write("hi")), context: Self.context(write: .ask))

        #expect(state.viewWent(Self.tab).isEmpty)
        #expect(!state.isWaiting)
    }

    @Test func allowanceIsDroppedWhenTheSessionEnds() {
        var state = TabClipboard(allowed: [.read])

        _ = clipboardReduce(state: &state, action: .asked(Self.tab, .write("hi")), context: Self.context(write: .ask))
        state.sessionEnded()

        #expect(state == TabClipboard(asked: 1))
    }

    @Test(arguments: [
        (ClipboardAccess.allow, ClipboardAccess.deny, [ClipboardEffect.reply(tab, "secret")]),
        (.deny, .allow, [.refuse(tab), .write("hi")]),
    ])
    func settingsReadAgainDecideWhatWaits(read: ClipboardAccess, write: ClipboardAccess, effects: [ClipboardEffect]) {
        var state = Self.readShown("secret")

        _ = clipboardReduce(state: &state, action: .asked(Self.tab, .write("hi")), context: Self.context(write: .ask))

        #expect(state.decideAgain(Self.tab, by: Self.context(read: read, write: write)) == effects)
        #expect(!state.isWaiting)
    }

    @Test func settingsThatStillAskLeaveTheQuestionsWaiting() {
        var state = Self.readShown()
        let before = state

        #expect(state.decideAgain(Self.tab, by: Self.context()).isEmpty)
        #expect(state == before)
    }

    @Test func readAllowedBySettingsBeforeItWasLookedAtReadsTheClipboardNow() {
        var state = TabClipboard()

        _ = clipboardReduce(state: &state, action: .asked(Self.tab, .read), context: Self.context(shown: false))

        #expect(state.decideAgain(Self.tab, by: Self.context(read: .allow)) == [.answer(Self.tab)])
    }
}
