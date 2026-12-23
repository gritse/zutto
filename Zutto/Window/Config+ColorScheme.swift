//
//  Config+ColorScheme.swift
//  Zutto
//

import SwiftUI

extension Config {
    /// Whether Zutto's window is dark or light with these settings, in the form
    /// `preferredColorScheme` takes: as the background is that they give, or else as the
    /// Mac is. Never none for that: SwiftUI keeps what it had before in part of the window
    /// then.
    ///
    /// - Parameter isMacDark: Whether the Mac shows the dark appearance.
    func colorScheme(isMacDark: Bool) -> ColorScheme {
        isBackgroundDark ?? isMacDark ? .dark : .light
    }
}
