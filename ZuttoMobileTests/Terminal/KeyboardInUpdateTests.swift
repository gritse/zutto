//
//  KeyboardInUpdateTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile
@testable import ZuttoTerminal

/// The keyboard moves in no update of SwiftUI's: it has the screen drawn again, and the app stood still when a tab was
/// swiped to with the keyboard up.
@MainActor
@Suite(.timeLimit(.minutes(2)), .serialized)
struct KeyboardInUpdateTests {
    /// The page as it was when the app stood still: the terminal of the shown tab, and over it a notice that scrolls
    /// where it does not fit.
    private struct Page: View {
        let shown: Shown
        let store: ZuttoStore

        var body: some View {
            TerminalSurface(store.terminal(for: shown.tab))
                .overlay {
                    ViewThatFits(in: .vertical) {
                        notice

                        ScrollView {
                            notice
                        }
                    }
                    .frame(maxWidth: 360)
                    .glassEffect(in: .rect(cornerRadius: 28, style: .continuous))
                    .padding(24)
                }
        }

        private var notice: some View {
            VStack(spacing: 16) {
                ProgressView()
                    .controlSize(.large)

                Text(verbatim: "Opening \(shown.tab.rawValue)")
                    .font(.headline)
            }
            .padding(24)
        }
    }

    @Observable
    final class Shown {
        var tab: WorkspaceTab.ID

        init(_ tab: WorkspaceTab.ID) {
            self.tab = tab
        }
    }

    /// Counts how often the keyboard is asked anew what it is to look like.
    private final class CountingTextView: MessageTextView {
        var reloads = 0

        override func reloadInputViews() {
            reloads += 1
            super.reloadInputViews()
        }
    }

    /// Hears of each move of the keyboard, and whether SwiftUI was updating one of our views just then.
    private final class Moves: NSObject {
        private(set) var all = 0
        private(set) var inAnUpdate = 0

        override init() {
            super.init()

            for name in [UIResponder.keyboardWillShowNotification, UIResponder.keyboardWillHideNotification, UIResponder.keyboardWillChangeFrameNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(moves), name: name, object: nil)
            }
        }

        @objc private func moves() {
            all += 1
            inAnUpdate += Thread.callStackSymbols.contains { $0.contains("updateUIView") } ? 1 : 0
        }
    }

    private let store = ZuttoStore.preview()

    private func tabs() throws -> [WorkspaceTab.ID] {
        try #require(store.machines[0].workspaces?.first { $0.name == "Storefront" }?.tabs.map(\.id))
    }

    private func surface(in controller: UIViewController?) -> SurfaceController? {
        controller as? SurfaceController ?? controller?.children.lazy.compactMap { surface(in: $0) }.first
    }

    /// The person taps the terminal, once it is there.
    private func type(in tab: WorkspaceTab.ID, on screen: HostedScreen) async {
        #expect(await eventually { screen.view(PhoneTerminalView.self)?.window != nil })
        store.terminal(for: tab).isFocused = true
        #expect(await eventually { screen.view(PhoneTerminalView.self)?.isFirstResponder == true })
    }

    /// The surface of a tab in a window, and the terminal's view in it, which has the keyboard.
    private func open(_ tab: WorkspaceTab.ID) async throws -> (HostedScreen, SurfaceController, PhoneTerminalView) {
        let screen = try HostedScreen(TerminalSurface(store.terminal(for: tab)))

        await type(in: tab, on: screen)

        return try (screen, #require(surface(in: screen.window.rootViewController)), #require(screen.view(PhoneTerminalView.self)))
    }

    /// Through SwiftUI, as a swipe does it.
    @Test func theKeyboardMovesInNoUpdateWhenThePageChangesItsTab() async throws {
        let tabs = try tabs()
        let shown = Shown(tabs[0])
        let screen = try HostedScreen(Page(shown: shown, store: store))

        defer { screen.close() }

        await type(in: tabs[0], on: screen)

        let moves = Moves()

        for tab in [tabs[1], tabs[0], tabs[2]] {
            let old = try #require(screen.view(PhoneTerminalView.self))

            shown.tab = tab
            #expect(await eventually { old.superview == nil })
            #expect(await eventually { screen.view(PhoneTerminalView.self)?.isFirstResponder == true })
        }

        #expect(moves.all > 0)
        #expect(moves.inAnUpdate == 0)
    }

    /// What `updateUIViewController` does when the page is handed another tab.
    @Test func theTerminalOfTheTabThatWentGivesTheKeyboardUpAfterwards() async throws {
        let tabs = try tabs()
        let (screen, surface, old) = try await open(tabs[0])

        defer { screen.close() }

        surface.show(store.terminal(for: tabs[1]), style: .standard)

        // It is not seen any more, by nobody, and the keyboard has not moved yet.
        #expect(old.alpha == 0 && old.accessibilityElementsHidden)
        #expect(!surface.hosted.contains(old))
        #expect(old.isFirstResponder)

        #expect(await eventually { old.superview == nil })
        #expect(await eventually { surface.hosted.first?.isFirstResponder == true })
    }

    /// The new terminal is painted while the old one still has the keyboard: its wish for it stood for nothing then.
    @Test func aTerminalThatComesInThatMomentHasTheKeyboard() async throws {
        let tabs = try tabs()
        let (screen, surface, old) = try await open(tabs[0])

        defer { screen.close() }

        surface.show(store.terminal(for: tabs[1]), style: .standard)

        let fresh = PhoneTerminalView(size: surface.sizeForAFreshView, style: surface.style, isDark: surface.isDark)

        surface.host(fresh)
        #expect(old.isFirstResponder)

        surface.restoreFocus(to: fresh)
        #expect(fresh.isFirstResponder)

        #expect(await eventually { old.superview == nil })
    }

    @Test func theFieldTakesTheKeyboardAfterItCameIntoTheWindow() async throws {
        let screen = try HostedScreen(Color.clear)
        let view = MessageTextView()
        let field = MessageFieldHandle()

        defer { screen.close() }

        field.holds(view)
        field.takeKeyboard()
        screen.window.addSubview(view)

        #expect(!view.isFirstResponder)
        #expect(await eventually { view.isFirstResponder })
    }

    /// The page goes into its card just then: the keyboard would lie over the cards.
    @Test func aFieldThatLostItsWishTakesNoKeyboard() async throws {
        let screen = try HostedScreen(Color.clear)
        let view = MessageTextView()
        let field = MessageFieldHandle()

        defer { screen.close() }

        field.holds(view)
        field.takeKeyboard()
        screen.window.addSubview(view)
        field.keepKeyboardAway(true)

        try await Task.sleep(for: .milliseconds(300))
        #expect(!view.isFirstResponder)
    }

    /// Claude Code starts in the tab, or ends, while the person is in the field.
    @Test func theKeyboardLearnsOfProseAfterwards() async throws {
        let screen = try HostedScreen(Color.clear)
        let view = CountingTextView()

        defer { screen.close() }

        screen.window.addSubview(view)
        #expect(view.becomeFirstResponder())

        let before = view.reloads

        view.write(prose: !(view.autocorrectionType == .default))

        #expect(view.reloads == before)
        #expect(await eventually { view.reloads == before + 1 })

        // Whoever has no keyboard any more asks for nothing.
        view.write(prose: !(view.autocorrectionType == .default))
        _ = view.resignFirstResponder()

        let after = view.reloads

        try await Task.sleep(for: .milliseconds(300))
        #expect(view.reloads == after)
    }
}
