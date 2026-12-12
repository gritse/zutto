//
//  TabClipboard.swift
//  Zutto
//

/// What a tab has of the clipboard's questions: what the person allowed it, and what
/// waits for them. It is the tab's, follows it when it moves, and is never saved nor
/// told to the agent: after a relaunch the tab asks once more.
nonisolated struct TabClipboard: Equatable, Sendable {
    /// What the person allowed the tab for as long as it runs ("Allow for This Tab").
    var allowed: Set<ClipboardKind> = []

    /// The question of each kind that waits, at most one: a newer one replaces it.
    var waiting: [ClipboardKind: ClipboardQuestion] = [:]

    /// How many questions the tab asked: the number of the last one.
    var asked = 0

    /// Whether a question waits for the person.
    var isWaiting: Bool {
        !waiting.isEmpty
    }

    /// The question the sheet shows while the tab is shown: the oldest that has its text.
    var questionToShow: ClipboardQuestion? {
        waiting.values.filter(\.isReady).min { $0.number < $1.number }
    }

    /// Makes a question wait for the person, in the place of one of its kind, which
    /// gets no answer of its own: one sheet, one reply.
    mutating func wait(for kind: ClipboardKind, text: String?) {
        asked += 1
        waiting[kind] = ClipboardQuestion(number: asked, kind: kind, text: text)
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
        waiting[.read] = read
    }

    /// The tab's terminal view is gone, its session running on: a read that waited is
    /// refused, for a program that still reads it, and a write is dropped.
    mutating func viewWent(_ tab: WorkspaceTab.ID) -> [ClipboardEffect] {
        let effects: [ClipboardEffect] = waiting[.read] == nil ? [] : [.refuse(tab)]

        waiting = [:]

        return effects
    }

    /// The tab's shell ended, or its session is gone: nothing waits, and what was
    /// allowed is asked again of the next shell.
    mutating func sessionEnded() {
        waiting = [:]
        allowed = []
    }

    /// The settings were read again: each question that waits is decided by the new
    /// ones, and stays when they say to ask.
    mutating func decideAgain(_ tab: WorkspaceTab.ID, by context: ClipboardContext) -> [ClipboardEffect] {
        var effects: [ClipboardEffect] = []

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
            [.reply(tab, text)]

        case (.read, nil):
            [.answer(tab)]

        case (.write, let text?):
            [.write(text)]

        case (.write, nil):
            []
        }
    }

    /// What denying the question does: a read gets the empty reply.
    func denied(_ question: ClipboardQuestion, in tab: WorkspaceTab.ID) -> [ClipboardEffect] {
        question.kind == .read ? [.refuse(tab)] : []
    }
}
