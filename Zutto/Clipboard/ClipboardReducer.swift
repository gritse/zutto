//
//  ClipboardReducer.swift
//  Zutto
//

/// A program in a tab reads or writes the clipboard through OSC 52 only as the settings
/// say (`clipboard-read`, ask by default, and `clipboard-write`, allow by default), or
/// as the person decides on a sheet that shows what would be read or written.
///
/// - A read that is refused, by the person, by the settings or for want of text on the
///   clipboard, is answered with an empty clipboard, so that the program stops waiting.
/// - A read is looked at only while its tab is shown, and what the sheet showed is what
///   is sent: the clipboard is not read a second time.
/// - One question of each kind waits in a tab; a newer one takes its place, and the
///   one it replaced gets no reply of its own.
/// - "Allow for This Tab" allows that kind of question in the tab until Zutto quits,
///   the tab closes or its shell ends; the other kind still asks.
nonisolated func clipboardReduce(state: inout TabClipboard, action: ClipboardAction, context: ClipboardContext) -> [ClipboardEffect] {
    switch action {
    case .asked(let tab, let ask):
        let kind = ask.kind
        let access = state.allowed.contains(kind) ? .allow : context.access(to: kind)

        switch (ask, access) {
        case (.read, .allow):
            return [.answer(tab)]

        case (.read, .deny):
            return [.refuse(tab)]

        case (.write(let text), .allow):
            return [.write(text)]

        case (.write, .deny):
            return []

        case (.read, .ask):
            state.wait(for: .read, text: nil)

            return context.isShown ? state.shown(tab) : []

        case (.write(let text), .ask):
            state.wait(for: .write, text: text)

            return []
        }

    case .looked(let tab, let number, let text):
        guard var read = state.waiting[.read], read.number == number, read.isLookedFor, context.isShown else {
            return []
        }

        guard let text, !text.isEmpty else {
            state.waiting[.read] = nil

            return [.refuse(tab)]
        }

        read.text = text
        read.isLookedFor = false
        state.waiting[.read] = read

        return []

    case .answered(let tab, let number, let answer):
        guard let question = state.waiting.values.first(where: { $0.number == number }), question.isReady else {
            return []
        }

        state.waiting[question.kind] = nil

        switch answer {
        case .deny:
            return state.denied(question, in: tab) + [.focus(tab)]

        case .allow:
            return state.allowed(question, in: tab) + [.focus(tab)]

        case .allowForTab:
            state.allowed.insert(question.kind)

            return state.allowed(question, in: tab) + [.focus(tab)]
        }
    }
}
