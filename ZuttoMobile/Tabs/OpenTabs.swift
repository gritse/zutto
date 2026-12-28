//
//  OpenTabs.swift
//  Zutto
//

import ZuttoEngine

/// Which tab a terminal's screen shows, and whether it shows the cards of all the tabs of
/// that workspace instead.
struct OpenTabs: Equatable {
    enum Phase {
        /// The terminal alone.
        case page

        /// The terminal shrinks into its card.
        case opening

        case cards

        /// The terminal grows out of the card that was chosen.
        case leaving
    }

    /// The tab whose terminal the screen has.
    private(set) var shown: WorkspaceTab.ID

    /// The tab the way back from the cards leads to: the shown one, or its neighbour once
    /// that was closed.
    private(set) var chosen: WorkspaceTab.ID

    private(set) var phase = Phase.page

    init(_ tab: WorkspaceTab.ID) {
        shown = tab
        chosen = tab
    }

    var showsCards: Bool {
        phase != .page
    }

    /// Shows another tab in place of this one, with no cards between.
    mutating func show(_ tab: WorkspaceTab.ID) {
        shown = tab
        chosen = tab
    }

    /// The tab after the shown one, or the one before it; `nil` at the end, and in the cards.
    func neighbour(among tabs: [WorkspaceTab.ID], forward: Bool) -> WorkspaceTab.ID? {
        guard phase == .page, let place = tabs.firstIndex(of: shown) else {
            return nil
        }

        let next = forward ? place + 1 : place - 1

        return tabs.indices.contains(next) ? tabs[next] : nil
    }

    mutating func openCards() {
        if phase == .page {
            phase = .opening
        }
    }

    mutating func finishOpening() {
        if phase == .opening {
            phase = .cards
        }
    }

    /// Whether a new tab can be made from the cards: not once they are left, as by the tap before.
    var canMakeTab: Bool {
        phase == .cards
    }

    /// Leaves the cards for a tab; `nil`: for the one the way back leads to.
    mutating func leaveCards(for tab: WorkspaceTab.ID? = nil) {
        guard phase == .cards else {
            return
        }

        show(tab ?? chosen)
        phase = .leaving
    }

    mutating func finishLeaving() {
        if phase == .leaving {
            phase = .page
        }
    }

    /// The workspace's tabs changed, by this phone or another Zutto. When the chosen one
    /// went, the one after it takes its place, or the last one before it, as in Safari.
    mutating func tabsChanged(from old: [WorkspaceTab.ID], to new: [WorkspaceTab.ID]) {
        guard !new.contains(chosen), let place = old.firstIndex(of: chosen) else {
            return
        }

        let next = old[place...].first { new.contains($0) } ?? old[..<place].last { new.contains($0) }

        chosen = next ?? chosen
    }
}
