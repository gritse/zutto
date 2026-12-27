//
//  ListRowIconView.swift
//  Zutto
//

import SwiftUI

/// The icon of a row, as wide as every other, so that the names line up.
struct ListRowIconView: View {
    let icon: ListRowIcon

    var body: some View {
        ZStack {
            switch icon {
            case .claude(let color):
                ClaudeLogo(color: color)

            case .symbol(let name, let color):
                Image(systemName: name)
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
            }
        }
        .frame(minWidth: 28)
    }
}

#Preview {
    HStack {
        ListRowIconView(icon: .claude(ClaudeLogo.clay))
        ListRowIconView(icon: .folder)
        ListRowIconView(icon: .symbol("terminal", .accentColor))
    }
}
