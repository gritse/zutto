//
//  EnvironmentValues+Reached.swift
//  Zutto
//

import SwiftUI

extension EnvironmentValues {
    /// Whether what a row shows is how it is now: `false` for what a machine had that
    /// cannot be reached, or had when the app ran before. A machine that was
    /// connected and is only being connected to again counts as reached, so that the
    /// list does not blink at every return to the app.
    @Entry var isReached = true
}
