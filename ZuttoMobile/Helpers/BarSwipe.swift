//
//  BarSwipe.swift
//  Zutto
//

import SwiftUI

/// A swipe to the side on a part of the navigation bar, as its title: a gesture on what
/// SwiftUI puts there is never told of a touch (seen on iOS 27.3), so this one is the bar's
/// own. Goes behind the screen's content.
struct BarSwipe: UIViewControllerRepresentable {
    let isEnabled: Bool

    /// The part of the bar, in the window.
    let area: CGRect

    let moved: (CGFloat) -> Void
    let ended: (_ distance: CGFloat, _ speed: CGFloat) -> Void

    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        let swipe = controller.swipe

        swipe.area = area
        swipe.moved = moved
        swipe.ended = ended

        if swipe.isEnabled != isEnabled {
            swipe.isEnabled = isEnabled

            // Once SwiftUI is through with its update, which nothing may change the screen in.
            if !isEnabled {
                Task { swipe.cutOff() }
            }
        }
    }

    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.leaveBar()
    }

    final class Controller: UIViewController {
        let swipe = SwipeRecognizer()

        override func viewDidLoad() {
            super.viewDidLoad()

            swipe.addTarget(self, action: #selector(swiped))
        }

        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)

            navigationController?.navigationBar.addGestureRecognizer(swipe)
        }

        /// The bar is the other screens' too.
        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)

            leaveBar()
            swipe.cutOff()
        }

        func leaveBar() {
            swipe.view?.removeGestureRecognizer(swipe)
        }

        @objc private func swiped() {
            swipe.report()
        }
    }
}
