//
//  HostedScreen.swift
//  ZuttoMobileTests
//

import SwiftUI
import Testing
import UIKit

/// A screen in a window of the app that hosts the tests, over the app's own: for what the
/// system does with a screen that is there, as a sheet it closes or a row it makes anew.
@MainActor
final class HostedScreen {
    let window: UIWindow

    init(_ screen: some View) throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)

        window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: screen)
        window.makeKeyAndVisible()
    }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
    }

    /// What is presented over the screen, topmost: a sheet or an alert.
    var presented: UIViewController? {
        var top = window.rootViewController?.presentedViewController

        while let next = top?.presentedViewController {
            top = next
        }

        return top
    }

    /// The first view of a kind, of the screen or of what is presented over it.
    func view<Kind: UIView>(_ kind: Kind.Type) -> Kind? {
        func first(in view: UIView) -> Kind? {
            view as? Kind ?? view.subviews.lazy.compactMap(first).first
        }

        return first(in: window)
    }

    /// How dark the darkest point is in a part of the screen, as it is drawn, from 0, black, to
    /// 1: what is greyed out has none that is black.
    func darkestPoint(in area: CGRect) throws -> Double {
        let picture = UIGraphicsImageRenderer(bounds: area).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }

        let drawn = try #require(picture.cgImage)
        var points = [UInt8](repeating: 0, count: drawn.width * drawn.height)

        let context = try #require(CGContext(
            data: &points,
            width: drawn.width,
            height: drawn.height,
            bitsPerComponent: 8,
            bytesPerRow: drawn.width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))

        context.draw(drawn, in: CGRect(x: 0, y: 0, width: drawn.width, height: drawn.height))

        return Double(points.min() ?? 255) / 255
    }
}

/// Waits until something holds; `false`: it did not, in the time there was.
@MainActor
func eventually(within limit: Duration = .seconds(20), _ holds: () -> Bool) async -> Bool {
    let end = ContinuousClock.now + limit

    while !holds() {
        guard ContinuousClock.now < end, (try? await Task.sleep(for: .milliseconds(50))) != nil else {
            return holds()
        }
    }

    return true
}
