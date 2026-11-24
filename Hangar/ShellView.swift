//
//  ShellView.swift
//  Hangar
//

import SwiftUI

/// A terminal running the user's login shell, styled from the config file.
struct ShellView: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let config = Config(dark: colorScheme == .dark)
        let fill = Color(nsColor: config.background).opacity(config.backgroundOpacity)

        TerminalHost(config: config)
            .padding(.horizontal, config.paddingX)
            .padding(.vertical, config.paddingY)
            // The terminal paints its own background, so only the padding around it is filled:
            // filling behind it too would double up a translucent background.
            .background(
                Border(x: config.paddingX, y: config.paddingY)
                    .fill(fill, style: FillStyle(eoFill: true))
            )
    }
}

#Preview {
    ShellView()
        .frame(width: 800, height: 400)
}
