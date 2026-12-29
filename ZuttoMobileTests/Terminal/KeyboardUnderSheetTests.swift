//
//  KeyboardUnderSheetTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoMobile
@testable import ZuttoTerminal

/// Nothing takes the keyboard while something is presented over its screen: it came up over the sheet for photos and
/// files, and what was typed went into the field behind it.
@MainActor
@Suite(.timeLimit(.minutes(2)), .serialized)
struct KeyboardUnderSheetTests {
    /// Counts how often the keyboard is loaded anew.
    private final class CountingTextView: MessageTextView {
        var reloads = 0

        override func reloadInputViews() {
            reloads += 1
            super.reloadInputViews()
        }
    }

    private func present(over screen: HostedScreen) async throws {
        screen.window.rootViewController?.present(UIViewController(), animated: false)
        #expect(await eventually { screen.presented?.viewIfLoaded?.window != nil })
    }

    private func dismiss(over screen: HostedScreen) async {
        screen.window.rootViewController?.dismiss(animated: false)
        #expect(await eventually { screen.presented == nil })
    }

    /// Longer than the look whether the sheet is gone.
    private func wait() async throws {
        try await Task.sleep(for: .milliseconds(500))
    }

    private func field(_ view: MessageTextView, on screen: HostedScreen) throws {
        try #require(screen.window.rootViewController?.view).addSubview(view)
    }

    /// Claude Code ends in the tab, or starts, while the sheet is there: the field takes a command from then on.
    @Test func theFieldLearnsOfProseOnceTheSheetIsGone() async throws {
        let screen = try HostedScreen(Color.clear)
        let view = CountingTextView()

        defer { screen.close() }

        try field(view, on: screen)
        view.write(prose: true)
        #expect(view.becomeFirstResponder())

        try await present(over: screen)

        // What made the fault: the field is still the first responder, with its keyboard put away.
        #expect(view.isFirstResponder)

        let before = view.reloads

        view.write(prose: false)
        try await wait()

        #expect(view.autocorrectionType == .no)
        #expect(view.reloads == before)

        await dismiss(over: screen)

        #expect(await eventually { view.reloads > before })
        #expect(view.isFirstResponder)
    }

    @Test func theFieldTakesTheKeyboardOnceTheSheetIsGone() async throws {
        let screen = try HostedScreen(Color.clear)
        let view = MessageTextView()
        let field = MessageFieldHandle()

        defer { screen.close() }

        try self.field(view, on: screen)
        field.holds(view)
        try await present(over: screen)

        field.takeKeyboard()
        try await wait()
        #expect(!view.isFirstResponder)

        await dismiss(over: screen)
        #expect(await eventually { view.isFirstResponder })
    }

    /// The page went into its card before the sheet was gone.
    @Test func aFieldThatLostItsWishUnderTheSheetTakesNoKeyboard() async throws {
        let screen = try HostedScreen(Color.clear)
        let view = MessageTextView()
        let field = MessageFieldHandle()

        defer { screen.close() }

        try self.field(view, on: screen)
        field.holds(view)
        try await present(over: screen)

        field.takeKeyboard()
        field.keepKeyboardAway(true)
        await dismiss(over: screen)

        try await wait()
        #expect(!view.isFirstResponder)
    }

    /// The looks end while the field is in no window, and the debt does not.
    @Test func aFieldThatLeftTheWindowUnderTheSheetIsStillOwedTheKeyboard() async throws {
        let screen = try HostedScreen(Color.clear)
        let view = MessageTextView()
        let field = MessageFieldHandle()

        defer { screen.close() }

        try self.field(view, on: screen)
        field.holds(view)
        try await present(over: screen)

        field.takeKeyboard()
        view.removeFromSuperview()
        try await wait()

        await dismiss(over: screen)
        try await wait()
        #expect(!view.isFirstResponder)

        try self.field(view, on: screen)
        #expect(await eventually { view.isFirstResponder })
    }

    /// The rename alert has a field of its own, and Claude Code ends behind it.
    @Test func theFieldOfAnAlertKeepsTheKeyboard() async throws {
        let screen = try HostedScreen(Color.clear)
        let view = CountingTextView()
        let alert = UIAlertController(title: "Rename Tab", message: nil, preferredStyle: .alert)

        defer { screen.close() }

        try field(view, on: screen)
        view.write(prose: true)
        #expect(view.becomeFirstResponder())

        alert.addTextField()
        screen.window.rootViewController?.present(alert, animated: false)

        let name = try #require(alert.textFields?.first)

        #expect(await eventually { name.window != nil })
        name.becomeFirstResponder()
        #expect(await eventually { name.isFirstResponder })

        let before = view.reloads

        view.write(prose: false)
        try await wait()

        #expect(name.isFirstResponder)
        #expect(view.reloads == before)
        await dismiss(over: screen)
    }

    private func surface(in controller: UIViewController?) -> SurfaceController? {
        controller as? SurfaceController ?? controller?.children.lazy.compactMap { surface(in: $0) }.first
    }

    /// The tab was connected to anew under the sheet, and is painted in a fresh view.
    @Test func aTerminalThatIsPaintedUnderTheSheetHasTheKeyboardOnceThatIsGone() async throws {
        let store = ZuttoStore.preview()
        let tab = try #require(store.machines[0].workspaces?.first { $0.name == "Storefront" }?.tabs.first)
        let terminal = store.terminal(for: tab.id)
        let screen = try HostedScreen(TerminalSurface(terminal))

        defer { screen.close() }

        #expect(await eventually { screen.view(PhoneTerminalView.self)?.window != nil })
        terminal.isFocused = true
        #expect(await eventually { screen.view(PhoneTerminalView.self)?.isFirstResponder == true })

        let surface = try #require(surface(in: screen.window.rootViewController))

        try await present(over: screen)

        // The view that goes is still the first responder, as the field is.
        #expect(surface.hosted.contains { $0.isFirstResponder })

        let fresh = PhoneTerminalView(size: surface.sizeForAFreshView, style: surface.style, isDark: surface.isDark)

        surface.host(fresh)
        try await wait()
        #expect(!fresh.isFirstResponder)

        await dismiss(over: screen)
        #expect(await eventually { fresh.isFirstResponder })
    }
}
