//
//  BarSwipeTests.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit
@testable import ZuttoMobile

/// A swipe on the bar that is cut off says so: the terminal would stay where the finger had it.
@MainActor
@Suite(.timeLimit(.minutes(1)), .serialized)
struct BarSwipeTests {
    private final class Heard {
        var ends: [CGFloat] = []
    }

    @Test func aSwipeEndsAsItsScreenGoes() async throws {
        let screen = try HostedScreen(EmptyView())

        defer { screen.close() }

        let bar = BarSwipe.Controller()
        let stack = UINavigationController(rootViewController: bar)
        let heard = Heard()

        screen.window.rootViewController = stack
        #expect(await eventually { bar.swipe.view is UINavigationBar })

        bar.swipe.ended = { distance, _ in heard.ends.append(distance) }
        bar.swipe.report(.began)

        stack.setViewControllers([UIViewController()], animated: false)
        #expect(await eventually { bar.swipe.view == nil && heard.ends == [0] })
    }

    /// As when the cards come under the finger.
    @Test func aSwipeThatIsSwitchedOffEnds() async throws {
        let heard = Heard()

        func swipe(isEnabled: Bool) -> some View {
            BarSwipe(isEnabled: isEnabled, area: .zero, moved: { _ in }, ended: { distance, _ in heard.ends.append(distance) })
        }

        let screen = try HostedScreen(EmptyView())

        defer { screen.close() }

        let host = UIHostingController(rootView: swipe(isEnabled: true))

        screen.window.rootViewController = UINavigationController(rootViewController: host)

        let bar = { (host.navigationController?.navigationBar.gestureRecognizers ?? []).lazy.compactMap { $0 as? SwipeRecognizer }.first }

        #expect(await eventually { bar() != nil })

        let recognizer = try #require(bar())

        recognizer.report(.began)
        host.rootView = swipe(isEnabled: false)
        #expect(await eventually { !recognizer.isEnabled && heard.ends == [0] })
    }

    @Test func aSwipeEndsOnce() {
        let swipe = SwipeRecognizer()
        let heard = Heard()

        swipe.ended = { distance, _ in heard.ends.append(distance) }
        swipe.cutOff()
        #expect(heard.ends.isEmpty)

        swipe.report(.began)
        swipe.cutOff()
        swipe.cutOff()
        #expect(heard.ends == [0])
    }
}
