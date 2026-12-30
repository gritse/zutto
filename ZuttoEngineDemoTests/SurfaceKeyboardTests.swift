//
//  SurfaceKeyboardTests.swift
//  ZuttoEngineDemoTests
//

import Testing
import UIKit
@testable import ZuttoEngine
@testable import ZuttoTerminal

/// Who has the keyboard, with a terminal's surface in the test app's own window,
/// where a view can really take it: a surface whose own screen is presented, what is
/// presented over a surface, and a text field that took the keyboard meanwhile.
@MainActor
@Suite(.serialized)
struct SurfaceKeyboardTests {
    private static let tab = WorkspaceTab.ID(rawValue: "00000000-0000-4000-8000-000000000001/00000000-0000-4000-8000-0000000000A1")!

    private func pause(_ milliseconds: Int = 600) async {
        try? await Task.sleep(for: .milliseconds(milliseconds))
    }

    /// The topmost screen of the app's window.
    private func top() throws -> UIViewController {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        let window = try #require(windows.first { $0.isKeyWindow } ?? windows.first)
        var controller = try #require(window.rootViewController)

        while let presented = controller.presentedViewController {
            controller = presented
        }

        return controller
    }

    /// A surface as a child of a screen, in sight, with a terminal's view in it.
    private func embedded(in parent: UIViewController) async -> (SurfaceController, PhoneTerminalView) {
        let surface = SurfaceController(terminal: ZuttoStore.live.terminal(for: Self.tab), style: .standard)

        parent.addChild(surface)
        surface.view.frame = parent.view.bounds.insetBy(dx: 0, dy: 150)
        parent.view.addSubview(surface.view)
        surface.didMove(toParent: parent)
        await pause()

        let view = PhoneTerminalView(size: surface.sizeForAFreshView, style: .standard, isDark: false)

        surface.host(view)

        return (surface, view)
    }

    private func remove(_ surface: SurfaceController, _ view: PhoneTerminalView) async {
        surface.focus(view, false)
        surface.willMove(toParent: nil)
        surface.view.removeFromSuperview()
        surface.removeFromParent()
        await pause(300)
    }

    /// A text field in a screen.
    private func field(in parent: UIViewController) -> UITextField {
        let field = UITextField(frame: CGRect(x: 20, y: 100, width: 200, height: 40))

        field.borderStyle = .roundedRect
        parent.view.addSubview(field)

        return field
    }

    /// A screen with a text field, presented over another.
    private func sheet(over parent: UIViewController) async -> (UIViewController, UITextField) {
        let sheet = UIViewController()

        sheet.view.backgroundColor = .systemBackground
        parent.present(sheet, animated: false)
        await pause()

        return (sheet, field(in: sheet))
    }

    @Test func aSurfaceInAScreenGetsTheKeyboard() async throws {
        let parent = try top()
        let (surface, view) = await embedded(in: parent)

        #expect(surface.isInSightAndUncovered)

        surface.focus(view, true)
        #expect(view.isFirstResponder)

        await remove(surface, view)
    }

    /// One that was taken away is out of sight at once, and stays so whatever the system says of
    /// it later.
    @Test func aSurfaceThatWasTakenAwayStaysOutOfSight() async throws {
        let parent = try top()
        let (surface, view) = await embedded(in: parent)

        #expect(surface.isInSight)

        surface.wasTakenAway()
        #expect(!surface.isInSight)

        surface.viewDidAppear(false)
        #expect(!surface.isInSight)

        await remove(surface, view)
    }

    /// A surface whose own screen is presented, as a terminal's page in a
    /// full-screen cover or a sheet, is not covered, and gets the keyboard at once.
    @Test(arguments: [UIModalPresentationStyle.fullScreen, .pageSheet])
    func aSurfaceInAPresentedScreenGetsTheKeyboard(style: UIModalPresentationStyle) async throws {
        let presenter = try top()
        let screen = UIViewController()

        screen.view.backgroundColor = .systemBackground
        screen.modalPresentationStyle = style
        presenter.present(screen, animated: false)
        await pause()

        let (surface, view) = await embedded(in: screen)

        #expect(surface.isInSightAndUncovered)

        surface.focus(view, true)
        #expect(view.isFirstResponder)

        await remove(surface, view)
        presenter.dismiss(animated: false)
        await pause()
    }

    /// Under a sheet whose field has the keyboard the terminal is owed it, takes it
    /// from nobody, and has it once the sheet is gone.
    @Test func theTerminalHasTheKeyboardItIsOwedOnceTheSheetIsGone() async throws {
        let parent = try top()
        let (surface, view) = await embedded(in: parent)
        let (_, sheetField) = await sheet(over: parent)

        #expect(sheetField.becomeFirstResponder())
        #expect(!surface.isInSightAndUncovered)

        surface.focus(view, true)
        await pause(500)

        #expect(sheetField.isFirstResponder)
        #expect(!view.isFirstResponder)

        parent.dismiss(animated: false)
        await pause(900)

        #expect(view.isFirstResponder)

        await remove(surface, view)
    }

    /// The terminal is owed the keyboard under a sheet; the sheet goes, and a field
    /// of the screen takes the keyboard before the debt is looked at: the field
    /// keeps it, and the wish went with it.
    @Test func aFieldThatTookTheKeyboardAfterASheetKeepsIt() async throws {
        let parent = try top()
        let (surface, view) = await embedded(in: parent)
        let own = field(in: parent)
        let (_, sheetField) = await sheet(over: parent)
        var said: [Bool] = []

        view.onFocus = { said.append($0) }

        #expect(sheetField.becomeFirstResponder())
        surface.focus(view, true)
        await pause(300)

        parent.dismiss(animated: false)
        await pause(50)
        #expect(own.becomeFirstResponder())

        await pause(900)

        #expect(own.isFirstResponder)
        #expect(!view.isFirstResponder)
        #expect(said == [false])

        // Nothing looks any more: the field can let go, and the terminal stays without.
        _ = own.resignFirstResponder()
        await pause(600)
        #expect(!view.isFirstResponder)

        own.removeFromSuperview()
        await remove(surface, view)
    }

    /// The keyboard the engine gives back by itself, to a view that took another's
    /// place, is taken from no field; on the person's word it is.
    @Test func theKeyboardIsRestoredOnlyWhereNothingElseHasIt() async throws {
        let parent = try top()
        let (surface, view) = await embedded(in: parent)
        let own = field(in: parent)
        var said: [Bool] = []

        view.onFocus = { said.append($0) }

        #expect(own.becomeFirstResponder())
        surface.restoreFocus(to: view)

        #expect(own.isFirstResponder)
        #expect(!view.isFirstResponder)
        #expect(said == [false])

        surface.focus(view, true)

        #expect(view.isFirstResponder)
        #expect(!own.isFirstResponder)

        surface.focus(view, false)
        said = []
        surface.restoreFocus(to: view)

        #expect(view.isFirstResponder)
        #expect(said == [true])

        own.removeFromSuperview()
        await remove(surface, view)
    }

    /// A keyboard the engine gives by itself is on its way, and the surface holds
    /// its sizes until it is shown, or was waited for long enough; one the person
    /// asked for moves the surface at once, and is held for by nothing.
    @Test func theSurfaceHoldsItsSizesForAKeyboardTheEngineGave() async throws {
        let parent = try top()
        let (surface, view) = await embedded(in: parent)

        surface.focus(view, true)

        #expect(view.isFirstResponder)
        #expect(!surface.awaitsKeyboard)

        surface.focus(view, false)
        await pause()
        surface.restoreFocus(to: view)

        #expect(view.isFirstResponder)
        #expect(surface.awaitsKeyboard)
        #expect(surface.holdsSizes)

        // Shown, or never, as where the Simulator has a keyboard of keys.
        await pause(1500)

        #expect(view.isFirstResponder)
        #expect(!surface.awaitsKeyboard)
        #expect(!surface.holdsSizes)

        await remove(surface, view)
    }
}
