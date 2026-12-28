//
//  TerminalTitle.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The title of a tab's terminal, on glass of its own that takes the room the bar's buttons
/// leave: the tab's icon and its name. Under a swipe the title of the tab that comes takes
/// its room from it.
struct TerminalTitle: View {
    @Environment(ZuttoStore.self) private var store

    let pager: TabPager

    /// Told where the names are that are seen, and not the one VoiceOver has.
    var namePlace = NamePlace()

    /// Shows the tab after this one, or the one before it: what a swipe does, for VoiceOver. `nil` where there is no
    /// other.
    var turn: ((_ forward: Bool) -> Void)?

    @State private var width: CGFloat = 0

    var body: some View {
        Color.clear
            // It asks for the screen's width, and the bar gives it what its buttons leave. The bar
            // of iOS 27.2 gives a title no more than it asks for, and a colour asks for ten points.
            .frame(idealWidth: pager.width, maxWidth: .infinity)
            .frame(height: 44)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
            .overlay(alignment: .leading) {
                ZStack(alignment: .leading) {
                    ForEach(bubbles) { bubble in
                        TitleBubble(icon: bubble.icon, name: bubble.name, width: bubble.width) { middle in
                            namePlace.name(of: bubble.id, isAt: middle, shown: pager.turns, isMoving: pager.isMoving)
                        }
                        .offset(x: bubble.place)
                        .transition(.identity)
                    }
                }
            }
            .onChange(of: pager.isMoving) {
                if !pager.isMoving {
                    namePlace.settle(on: pager.turns)
                }
            }
            // The bar is drawn apart from the screen, whose animations do not reach it.
            .animation(pager.animation, value: pager.progress)
            // Apart from what is seen: `turn` comes and goes with the other tabs, as a swipe makes one, and bubbles in
            // an `if` with it would be made anew on their way.
            .accessibilityRepresentation { spoken }
    }

    /// The title of the shown tab as VoiceOver has it, which adjusts it with a swipe up or down where there are others.
    @ViewBuilder private var spoken: some View {
        if let (icon, name) = look(of: .tab(pager.tabs.shown)) {
            let title = TitleBubble(icon: icon, name: name, width: width)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)

            if let turn {
                title
                    .accessibilityHint(Text("Shows the tab beside it"))
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: turn(true)
                        case .decrement: turn(false)
                        @unknown default: break
                        }
                    }
            } else {
                title
            }
        }
    }

    /// One of the bubbles, known by the number of its tab's turn (`TabPager.turns`).
    private struct Bubble: Identifiable {
        let id: Int
        let icon: ListRowIcon
        let name: Text
        let width: CGFloat

        /// Where it begins.
        let place: CGFloat
    }

    private var bubbles: [Bubble] {
        let split = TitleSplit(width: width, progress: pager.neighbour == nil ? 0 : pager.progress)
        let isAtRight = pager.isNeighbourAtRight
        var bubbles: [Bubble] = []

        if let (icon, name) = look(of: .tab(pager.tabs.shown)) {
            bubbles.append(Bubble(id: pager.turns, icon: icon, name: name, width: split.leaving, place: isAtRight ? 0 : width - split.leaving))
        }

        if let neighbour = pager.neighbour, let (icon, name) = look(of: neighbour) {
            bubbles.append(Bubble(id: pager.turns + 1, icon: icon, name: name, width: split.arriving, place: isAtRight ? width - split.arriving : 0))
        }

        return bubbles
    }

    private func look(of tab: TabSwipe.Neighbour) -> (ListRowIcon, Text)? {
        switch tab {
        case .tab(let id):
            store.tab(id).map { (ListRowIcon(of: $0, in: store.workspace($0.workspace)), Text(verbatim: $0.label)) }

        case .new:
            (.symbol("plus", .secondary), Text("New Tab"))
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    TerminalTitle(pager: TabPager(store.tabsWithNews[0].id))
        .padding()
        .environment(store)
}
