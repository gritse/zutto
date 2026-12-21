//
//  OutlineIconGrey.swift
//  SidebarOutline
//

import SwiftUI

/// The grey of an icon in a sidebar's `List`: darker than the text's `.secondary` in the
/// light, lighter in the dark, and mixed with what the sidebar lets through (measured on
/// macOS 27.2: see `Fidelity/README.md` in the tests).
nonisolated struct OutlineIconGrey: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> some ShapeStyle {
        let isDark = environment.colorScheme == .dark
        let grey = isDark ? Color.white.opacity(0.42) : Color.black.opacity(0.5)

        return grey.blendMode(isDark ? .plusLighter : .plusDarker)
    }
}
