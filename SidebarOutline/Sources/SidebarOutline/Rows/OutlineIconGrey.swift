//
//  OutlineIconGrey.swift
//  SidebarOutline
//

import SwiftUI

/// The grey of an icon in a sidebar's `List`: a little stronger than the text's
/// `.secondary`, and mixed with what the sidebar lets through (measured on macOS 27.2: see
/// `Fidelity/README.md` in the tests).
nonisolated struct OutlineIconGrey: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        let isActive = environment.appearsActive

        // On the accent colour, plain white. In the dark a lighter grey, in the light a darker.
        return environment.backgroundProminence == .increased
            ? Color.white.opacity(0.7).blendMode(.normal)
            : environment.colorScheme == .dark
                ? Color.white.opacity(isActive ? 0.4 : 0.3).blendMode(.plusLighter)
                : Color.black.opacity(isActive ? 0.5 : 0.4).blendMode(.plusDarker)
    }
}
