//
//  ClipboardReducer.swift
//  Zutto
//

/// A program in a tab reads or writes the clipboard through OSC 52 only as the settings
/// say (`clipboard-read`, ask by default, and `clipboard-write`, allow by default), or
/// as the person decides on a sheet that shows what would be read or written.
///
/// - `deny` in the settings wins over what the person allowed the tab.
/// - A read that is refused, by the person, by the settings or for want of text on the
///   clipboard, is answered with an empty clipboard, so that the program stops waiting.
/// - A read is looked at only while its tab is shown, and what the sheet showed is what
///   is sent: the clipboard is not read a second time.
/// - A read that comes while one waits joins it: one sheet, one reply, for the latest.
///   A write takes the place of the one before, which gets no answer of its own.
/// - After the person denied a read, the tab's reads are refused without asking for a
///   while (`ClipboardEffect.endRefusing`), so that a program that asks again and
///   again does not hold the window.
/// - "Allow for This Tab" allows that kind of question in the tab until Zutto quits,
///   the tab closes or gets another shell; the other kind still asks.
nonisolated func clipboardReduce(state: inout TabClipboard, action: ClipboardAction, context: ClipboardContext) -> [ClipboardEffect] {
    switch action {
    case .asked(let tab, let ask, let asker):
        return reduceAsk(ask, by: asker, in: tab, state: &state, context: context)

    case .looked(let tab, let number, let text, let isConcealed):
        guard var read = state.waiting[.read], read.number == number, read.isLookedFor, context.isShown else {
            return []
        }

        guard let text, !text.isEmpty else {
            state.waiting[.read] = nil

            return [.refuse(read.reader(in: tab))]
        }

        read.text = text
        read.isConcealed = isConcealed
        read.isLookedFor = false
        read.asksForAttention = true
        state.waiting[.read] = read

        return []

    case .answered(let tab, let number, let answer):
        guard let question = state.waiting.values.first(where: { $0.number == number }), question.isReady else {
            return []
        }

        state.waiting[question.kind] = nil

        switch answer {
        case .deny where question.kind == .read:
            state.refusingReads = number

            return state.denied(question, in: tab) + [.focus(tab), .endRefusing(tab, number: number)]

        case .deny:
            return [.focus(tab)]

        case .allow:
            return state.allowed(question, in: tab) + [.focus(tab)]

        case .allowForTab:
            state.allowed.insert(question.kind)

            return state.allowed(question, in: tab) + [.focus(tab)]
        }

    case .refusingEnded(_, let number):
        if state.refusingReads == number {
            state.refusingReads = nil
        }

        return []
    }
}

/// What a program's question comes to: decided at once by the settings or what the
/// person allowed, or waiting for the person.
private nonisolated func reduceAsk(
    _ ask: ClipboardAsk,
    by asker: TerminalForeground?,
    in tab: WorkspaceTab.ID,
    state: inout TabClipboard,
    context: ClipboardContext
) -> [ClipboardEffect] {
    let setting = context.access(to: ask.kind)
    let access = setting != .deny && state.allowed.contains(ask.kind) ? .allow : setting

    switch (ask, access) {
    case (.read(let selection), .allow):
        return [.answer(ClipboardReader(tab: tab, selection: selection, asker: asker, checksFirst: false))]

    case (.read(let selection), .deny):
        return [.refuse(ClipboardReader(tab: tab, selection: selection, asker: asker, checksFirst: false))]

    case (.write(let text), .allow):
        return [.write(text)]

    case (.write, .deny):
        return []

    case (.read(let selection), .ask) where state.refusingReads != nil:
        return [.refuse(ClipboardReader(tab: tab, selection: selection, asker: asker, checksFirst: false))]

    case (.read(let selection), .ask):
        if var read = state.waiting[.read] {
            read.selection = selection
            read.asker = asker ?? read.asker
            state.waiting[.read] = read

            return []
        }

        state.wait(for: .read, text: nil, asksForAttention: !context.isShown, selection: selection, asker: asker)

        return context.isShown ? state.shown(tab) : []

    case (.write(let text), .ask):
        state.wait(for: .write, text: text, asksForAttention: true)

        return []
    }
}
