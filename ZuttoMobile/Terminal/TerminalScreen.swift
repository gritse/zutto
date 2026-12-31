//
//  TerminalScreen.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine
import ZuttoTerminal

/// One tab's terminal, and the cards of all the tabs of its workspace, which it shrinks
/// into. A swipe on the title leads to the tab beside it. The terminal's background goes on under the bar and down to the screen's edges.
struct TerminalScreen: View {
    @Environment(ZuttoStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    private let pictures: TerminalPictures
    private let drafts: MessageDrafts

    /// The tab that is shown, and the way to another.
    @State private var pager: TabPager

    /// The tab that is shown, for the next run (`MachinesScreen` opens it).
    @SceneStorage(OpenTab.key) private var openTab = ""

    /// The workspace whose tabs are shown as cards.
    @State private var workspace: Workspace.ID?

    @State private var cards = CardFrames()

    /// Whether the terminal is drawn in its card's place, or on its way there.
    @State private var isShrunk = false

    /// The workspace a swipe on the title began in: the shown tab may be closed under the finger.
    @State private var swiped: Workspace.ID?

    /// Where the title is, in the window.
    @State private var titleArea = CGRect.zero
    @State private var namePlace = NamePlace()

    init(id: WorkspaceTab.ID, pictures: TerminalPictures, drafts: MessageDrafts, pager: TabPager? = nil) {
        self.pictures = pictures
        self.drafts = drafts
        _pager = State(initialValue: pager ?? TabPager(id))
    }

    var body: some View {
        let terminal = store.terminal(for: tabs.shown)
        let isGone = terminal.cover == .gone && pager.staysOnlyForItsTab

        ZStack(alignment: .topLeading) {
            if tabs.showsCards {
                overview
                    .opacity(isShrunk ? 1 : 0)
            }

            TerminalPage(
                terminal: terminal,
                style: style,
                pictures: pictures,
                drafts: drafts,
                isLeaving: tabs.phase == .opening || tabs.phase == .cards,
                isLeft: pager.isTurning,
                isHidden: tabs.showsCards || pager.isTurning,
                onTextSize: tabs.phase == .page ? { store.terminalTextSize = $0 } : nil,
                namePlace: namePlace
            )
            .modifier(PageFlight(
                isShrunk: isShrunk && !reducesMotion,
                card: tabs.phase == .cards ? nil : cards.frames[tabs.shown]
            ))
            .modifier(PagerOffset(pager: pager))
            .opacity(tabs.phase == .cards || (reducesMotion && isShrunk) ? 0 : 1)
            .allowsHitTesting(!tabs.showsCards)
            .accessibilityHidden(tabs.showsCards)

            NeighbourPage(pager: pager, pictures: pictures)
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { pager.width = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { namePlace.screen = $0 }
        .coordinateSpace(.named(CardFrames.space))
        .environment(cards)
        .background {
            PagesBackground(pager: pager, color: background)
        }
        .background {
            SwipeBack(isEnabled: !tabs.showsCards)

            // Also while a tab comes: the swipe would lead back to the list otherwise.
            BarSwipe(
                isEnabled: !tabs.showsCards,
                area: titleArea,
                moved: { swipe(to: $0) },
                ended: { swipeEnded(distance: $0, speed: $1) }
            )
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(tabs.showsCards)
        // The look it has anyway: on an iPhone Duo where the keyboard was up, the bar may miss that the look changes, and
        // the clock with it (iOS 27.2 and 27.3).
        .toolbarColorScheme(colorScheme, for: .navigationBar)
        .toolbar {
            if !tabs.showsCards, let tab = store.tab(tabs.shown) {
                ToolbarItem(placement: .principal) {
                    let hasOthers = (store.workspace(tab.workspace)?.tabs.count ?? 0) > 1

                    TerminalTitle(pager: pager, namePlace: namePlace, turn: hasOthers ? { turn(forward: $0) } : nil)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { titleArea = $0 }
                }

                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Tabs", systemImage: "square.on.square") { openCards(from: tab) }
                        .disabled(pager.isTurning)

                    TabMenu(tab: tab) { show($0) }
                }
            }
        }
        .onAppear {
            pager.onTurn = { [store] left, isOnTheWay in
                store.terminal(for: left).refuseKeys(isOnTheWay)
            }
        }
        .onChange(of: pager.destination, initial: true) {
            if store.keepsUnfinished {
                openTab = pager.destination.rawValue
            }
        }
        .onChange(of: isGone, initial: true) {
            // The tab was closed, here or on another Zutto.
            if isGone {
                dismiss()
            }
        }
        .onChange(of: tabs.phase) {
            // Only now is the terminal in the place of the card it grows out of.
            if tabs.phase == .leaving {
                grow()
            }
        }
        .task(id: tabs.phase) {
            // The shown tab may have no card, as one that was closed just then.
            if tabs.phase == .opening, (try? await Task.sleep(for: .milliseconds(300))) != nil {
                shrink()
            }
        }
    }

    private var tabs: OpenTabs {
        pager.tabs
    }

    private var overview: some View {
        let shown = workspace.flatMap { store.workspace($0) }

        return TabsOverview(
            tabs: shown?.tabs ?? [],
            current: tabs.shown,
            pictures: pictures,
            background: background,
            canMakeTabs: shown?.takesChanges == true,
            open: { pager.tabs.leaveCards(for: $0) },
            makeTab: { makeTab() },
            finish: { pager.tabs.leaveCards() },
            cameIntoSight: { cardCame(of: $0) },
            tabsChanged: { tabsChanged(from: $0, to: $1) }
        )
    }

    private var background: Color {
        (colorScheme == .dark ? style.dark : style.light).background
    }

    private var style: TerminalStyle {
        .standard.sized(store.terminalTextSize)
    }

    private var title: String {
        let label = tabs.showsCards ? workspace.flatMap { store.workspace($0)?.label } : store.tab(tabs.shown)?.label

        return label ?? ""
    }

    private func show(_ tab: WorkspaceTab.ID) {
        pictures.take(of: store.terminal(for: tabs.shown))
        pager.tabs.show(tab)
    }

    /// The tab beside the shown one in its workspace, at once and without a new one at the end. VoiceOver says which
    /// one it is, as it says nothing by itself of a title that is another.
    private func turn(forward: Bool) {
        let workspace = store.tab(tabs.shown).flatMap { store.workspace($0.workspace) }

        if !pager.isTurning, let next = tabs.neighbour(among: workspace?.tabs.map(\.id) ?? [], forward: forward) {
            show(next)

            if let label = store.tab(next)?.label {
                AccessibilityNotification.Announcement(label).post()
            }
        }
    }

    private func swipe(to distance: CGFloat) {
        if let workspace = store.tab(tabs.shown)?.workspace, workspace != swiped {
            swiped = workspace
        }

        let workspace = swiped.flatMap { store.workspace($0) }

        pager.move(to: distance, among: workspace?.tabs.map(\.id) ?? [], canMakeTabs: workspace?.takesChanges == true)
    }

    private func swipeEnded(distance: CGFloat, speed: CGFloat) {
        pager.lift(distance: distance, speed: speed) {
            if let tab = store.tab(tabs.shown) {
                store.newTab(beside: tab)
            } else {
                swiped.flatMap { store.workspace($0) }.flatMap { store.newTab(in: $0.id) }
            }
        } leaving: {
            pictures.take(of: store.terminal(for: tabs.shown))
        }
    }

    private func openCards(from tab: WorkspaceTab) {
        let terminal = store.terminal(for: tab.id)

        pictures.take(of: terminal)
        terminal.isFocused = false
        cards.frames = [:]
        workspace = tab.workspace
        pager.tabs.openCards()
    }

    /// The terminal shrinks once it is known where to.
    private func cardCame(of tab: WorkspaceTab.ID) {
        if tab == tabs.shown, tabs.phase == .opening {
            shrink()
        }
    }

    private func shrink() {
        guard !isShrunk else {
            return
        }

        EndingAnimation()(.smooth(duration: 0.35), limit: .milliseconds(700)) {
            isShrunk = true
        } completion: {
            pager.tabs.finishOpening()
        }
    }

    private func grow() {
        EndingAnimation()(.smooth(duration: 0.35), limit: .milliseconds(700)) {
            isShrunk = false
        } completion: {
            pager.tabs.finishLeaving()
        }
    }

    /// What went wrong is said by the failure's own notice.
    private func makeTab() {
        if tabs.canMakeTab, let current = store.tab(tabs.chosen), let new = store.newTab(beside: current) {
            pager.tabs.leaveCards(for: new)
        }
    }

    /// Without tabs the workspace is gone too, and the list is what is left.
    private func tabsChanged(from old: [WorkspaceTab.ID], to new: [WorkspaceTab.ID]) {
        pager.tabs.tabsChanged(from: old, to: new)

        if new.isEmpty {
            dismiss()
        }
    }
}

#Preview {
    let store = ZuttoStore.preview()

    NavigationStack {
        TerminalScreen(id: store.tabsWithNews[0].id, pictures: TerminalPictures(), drafts: MessageDrafts(store.messages))
    }
    .environment(store)
}
