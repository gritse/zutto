//
//  SwipeBack.swift
//  Zutto
//

import SwiftUI

/// Whether a swipe to the right leads back to the screen before. The system's begins
/// anywhere on a screen, also where the back button is hidden. Goes behind the screen's
/// content.
struct SwipeBack: UIViewControllerRepresentable {
    let isEnabled: Bool

    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.isSwipeEnabled = isEnabled
    }

    /// The screens before it have the same gestures.
    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.isSwipeEnabled = true
    }

    final class Controller: UIViewController {
        private weak var stack: UINavigationController?

        var isSwipeEnabled = true {
            didSet {
                apply()
            }
        }

        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)

            stack = navigationController
            apply()
        }

        private func apply() {
            stack?.interactivePopGestureRecognizer?.isEnabled = isSwipeEnabled
            stack?.interactiveContentPopGestureRecognizer?.isEnabled = isSwipeEnabled
        }
    }
}
