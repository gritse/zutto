//
//  SystemAppearance.swift
//  Zutto
//

import AppKit
import Observation

/// Whether the Mac shows the dark appearance, as the app has it, which Zutto gives none of
/// its own. A window's is another matter: Zutto's own follows the terminal's background
/// (`Config.isBackgroundDark`), and its theme for the Mac's appearance is not to be chosen
/// by that.
@Observable
final class SystemAppearance {
    private(set) var isDark: Bool

    @ObservationIgnored private var observation: NSKeyValueObservation?

    init() {
        isDark = NSApplication.shared.effectiveAppearance.isDark

        observation = NSApplication.shared.observe(\.effectiveAppearance) { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.look()
            }
        }
    }

    /// The appearance also changes from one dark one to another, as with more contrast.
    private func look() {
        let isDark = NSApplication.shared.effectiveAppearance.isDark

        if isDark != self.isDark {
            self.isDark = isDark
        }
    }
}
