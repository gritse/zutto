//
//  SearchHandler.swift
//  Hangar
//

/// Carries out what the search of a tab asks of that tab's terminal, and reports the
/// answers as actions.
///
/// A search runs on the main actor, in the terminal's own buffer, and counts every
/// match in the scrollback. So the search for a text that is being typed waits until
/// the typing pauses, and a newer text takes its place: one search for a word, not one
/// for each of its letters. Going to the next or the previous match does not wait.
final class SearchHandler {
    /// How long after the last keystroke the terminal is searched.
    static let usualDelay = Duration.milliseconds(120)

    /// Receives an answer, as the action that tells the search of that tab.
    var onAction: (SearchAction, WorkspaceTab.ID) -> Void = { _, _ in }

    private let sessions: any TerminalSessionManaging

    /// What waits for the typing to pause. Without it, every search runs at once.
    private let typing: Debouncer<WorkspaceTab.ID>?

    /// The search that waits for the typing in a tab to pause.
    private var waiting: [WorkspaceTab.ID: () -> Void] = [:]

    /// - Parameters:
    ///   - sessions: What runs the terminals that are searched.
    ///   - delay: How long after the last keystroke the terminal is searched. With
    ///     `nil` it is searched at once, as tests and previews want it.
    init(sessions: any TerminalSessionManaging, delay: Duration?) {
        self.sessions = sessions

        typing = delay.map { Debouncer(delay: $0) }
    }

    func execute(_ effect: SearchEffect, in tab: WorkspaceTab.ID) {
        switch effect {
        case .find(let text, let isCaseSensitive, .latest):
            findOnceTypingPauses(text, isCaseSensitive: isCaseSensitive, in: tab)

        case .find(let text, let isCaseSensitive, let direction):
            // The text that was just typed is searched for first, so that "next" and
            // "previous" go on from its match.
            runWaiting(in: tab)
            find(text, isCaseSensitive: isCaseSensitive, direction, in: tab)

        case .clear:
            dropWaiting(in: tab)
            sessions.clearSearch(in: tab)

        case .readSelection:
            onAction(.selectionRead(sessions.selectedText(in: tab)), tab)
        }
    }

    private func findOnceTypingPauses(_ text: String, isCaseSensitive: Bool, in tab: WorkspaceTab.ID) {
        guard let typing else {
            find(text, isCaseSensitive: isCaseSensitive, .latest, in: tab)

            return
        }

        waiting[tab] = { [weak self] in
            self?.find(text, isCaseSensitive: isCaseSensitive, .latest, in: tab)
        }

        typing.schedule(tab) { [weak self] in
            self?.runWaiting(in: tab)
        }
    }

    private func find(_ text: String, isCaseSensitive: Bool, _ direction: SearchDirection, in tab: WorkspaceTab.ID) {
        let matches = sessions.search(for: text, isCaseSensitive: isCaseSensitive, direction, in: tab)

        onAction(.matched(text: text, matches), tab)
    }

    /// Runs the search that waits for the typing in the tab to pause, now.
    private func runWaiting(in tab: WorkspaceTab.ID) {
        let search = waiting[tab]

        dropWaiting(in: tab)
        search?()
    }

    /// Drops the search that waits for the typing in the tab to pause.
    private func dropWaiting(in tab: WorkspaceTab.ID) {
        waiting[tab] = nil
        typing?.cancel(tab)
    }
}
