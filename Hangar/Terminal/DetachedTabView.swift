//
//  DetachedTabView.swift
//  Hangar
//

import SwiftUI

/// What the window shows in place of a tab's terminal while the tab is detached: a
/// note, on the terminal's background. The tab's shell runs on meanwhile.
struct DetachedTabView: View {
    let config: Config

    var body: some View {
        Text("Detached. Reattach Tab shows it again.")
            // The terminal's own text color, toned down: the system's secondary color
            // follows the appearance, and the background follows the theme.
            .foregroundStyle(Color(nsColor: config.foreground).opacity(0.6))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: config.background))
    }
}

#Preview("Default colors") {
    DetachedTabView(config: Config())
        .frame(width: 500, height: 300)
}

#Preview("Dark theme") {
    DetachedTabView(config: Config(values: ["background": ["#1f1f24"], "foreground": ["#dddddd"]]))
        .frame(width: 500, height: 300)
}
