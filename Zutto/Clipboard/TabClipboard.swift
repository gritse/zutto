//
//  TabClipboard.swift
//  Zutto
//

/// What a tab has of the clipboard's questions: what the person allowed it, and what
/// waits for them. It is the tab's, follows it when it moves, and is never saved nor
/// told to the agent: after a relaunch the tab asks once more.
nonisolated struct TabClipboard: Equatable, Sendable {
    /// What the person allowed the tab's shell for as long as it runs ("Allow for This
    /// Tab"). A new shell or session in the tab asks again.
    var allowed: Set<ClipboardKind> = []

    /// The question of each kind that waits, at most one: a read that comes while one
    /// waits joins it, a write takes the place of the one before.
    var waiting: [ClipboardKind: ClipboardQuestion] = [:]

    /// How many questions the tab asked: the number of the last one.
    var asked = 0

    /// The number of the read the person denied, while the tab's reads are refused
    /// without asking for a while after it, so that a program that asks again and
    /// again does not hold the window. `nil` otherwise.
    var refusingReads: Int?

    /// The session the tab's shell ran in when a question came or a kind was allowed,
    /// while either is there: another one is a new shell.
    var session: SessionID?

    /// Whether anything of the clipboard is kept for the tab: a question, an allowance
    /// or the quiet after a denied read.
    var hasAnything: Bool {
        isWaiting || !allowed.isEmpty || refusingReads != nil
    }

    /// Whether a question waits for the person.
    var isWaiting: Bool {
        !waiting.isEmpty
    }

    /// Whether the tab asks for attention for a question that waits.
    var asksForAttention: Bool {
        waiting.values.contains(where: \.asksForAttention)
    }

    /// The question the sheet shows while the tab is shown: the oldest that has its text.
    var questionToShow: ClipboardQuestion? {
        waiting.values.filter(\.isReady).min { $0.number < $1.number }
    }

    /// Makes a question wait for the person.
    mutating func wait(for kind: ClipboardKind, text: String?, asksForAttention: Bool, selection: String = "c", asker: TerminalForeground? = nil) {
        asked += 1
        waiting[kind] = ClipboardQuestion(number: asked, kind: kind, text: text, selection: selection, asker: asker, asksForAttention: asksForAttention)
    }

    /// The tab is shown: a read that was not looked at is.
    mutating func shown(_ tab: WorkspaceTab.ID) -> [ClipboardEffect] {
        guard var read = waiting[.read], read.text == nil, !read.isLookedFor else {
            return []
        }

        read.isLookedFor = true
        waiting[.read] = read

        return [.look(tab, number: read.number)]
    }

    /// The tab is not shown: a read forgets the text it was shown, which may be another
    /// once the tab is shown again. A write keeps its text, which is the program's.
    mutating func hidden() {
        guard var read = waiting[.read], read.text != nil || read.isLookedFor else {
            return
        }

        read.text = nil
        read.isLookedFor = false
        read.isConcealed = false
        waiting[.read] = read
    }

    /// Nothing waits any more: a read that waited is refused, for a program that still
    /// reads it, and a write is dropped.
    mutating func dropQuestions(_ tab: WorkspaceTab.ID) -> [ClipboardEffect] {
        let effects = waiting[.read].map { [ClipboardEffect.refuse($0.reader(in: tab))] } ?? []

        waiting = [:]

        return effects
    }

    /// The tab's shell ended, or the tab is to get another one: what waited is
    /// refused or dropped, and what was allowed is asked again of the next shell.
    mutating func shellEnded(_ tab: WorkspaceTab.ID) -> [ClipboardEffect] {
        allowed = []
        refusingReads = nil

        return dropQuestions(tab)
    }

    /// The settings were read again: what they deny is not allowed any more, and each
    /// question that waits is decided by them, and stays when they say to ask.
    mutating func decideAgain(_ tab: WorkspaceTab.ID, by context: ClipboardContext) -> [ClipboardEffect] {
        var effects: [ClipboardEffect] = []

        for kind in [ClipboardKind.read, .write] where context.access(to: kind) == .deny {
            allowed.remove(kind)
        }

        for (kind, question) in waiting.sorted(by: { $0.value.number < $1.value.number }) {
            switch context.access(to: kind) {
            case .ask:
                continue

            case .allow:
                effects += allowed(question, in: tab)

            case .deny:
                effects += denied(question, in: tab)
            }

            waiting[kind] = nil
        }

        return effects
    }

    /// What allowing the question does, once: the text shown is what is sent, and a read
    /// that was not looked at reads the clipboard now.
    func allowed(_ question: ClipboardQuestion, in tab: WorkspaceTab.ID) -> [ClipboardEffect] {
        switch (question.kind, question.text) {
        case (.read, let text?):
            [.reply(question.reader(in: tab), text)]

        case (.read, nil):
            [.answer(question.reader(in: tab))]

        case (.write, let text?):
            [.write(text)]

        case (.write, nil):
            []
        }
    }

    /// What denying the question does: a read gets the empty reply.
    func denied(_ question: ClipboardQuestion, in tab: WorkspaceTab.ID) -> [ClipboardEffect] {
        question.kind == .read ? [.refuse(question.reader(in: tab))] : []
    }
}
