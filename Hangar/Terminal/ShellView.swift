//
//  ShellView.swift
//  Hangar
//

import SwiftUI

/// The terminal area of a tab: the terminal on the configured background, with the
/// configured padding around it. Without a terminal it shows just the background.
struct ShellView: View {
    let terminal: HangarTerminalView?
    let config: Config

    var body: some View {
        ZStack {
            if let terminal {
                TerminalHost(terminal: terminal)
                    .id(ObjectIdentifier(terminal))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, config.paddingX)
        .padding(.vertical, config.paddingY)
        .background(Color(nsColor: config.background))
    }
}

#Preview {
    ShellView(terminal: nil, config: Config(values: ["background": ["#1f1f24"], "window-padding-x": ["10"]]))
        .frame(width: 500, height: 300)
}
