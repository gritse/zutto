//
//  ClickedPicture.swift
//  Zutto
//

import CoreGraphics
import Observation

/// The picture that was under the pointer when a pane's context menu was opened with a
/// click in its terminal: what "Copy Image" copies, whatever the screen shows by then.
/// Every terminal view has one.
///
/// It is there only while the menu is open, so that no pixels are kept for longer: take it
/// from here when it is needed, as what captures it keeps it.
@Observable
final class ClickedPicture {
    /// The picture in the size the program sent it. `nil` when there was none under the
    /// pointer, and while no menu is open.
    private(set) var image: CGImage?

    /// Has the image while the menu is open.
    ///
    /// - Parameter openMenu: Opens the menu, and returns once it is closed and what was
    ///   chosen in it is done, as AppKit's handling of a click does.
    func hold(_ image: CGImage?, whileOpen openMenu: () -> Void) {
        self.image = image

        defer {
            self.image = nil
        }

        openMenu()
    }
}
