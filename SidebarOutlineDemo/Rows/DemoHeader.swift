//
//  DemoHeader.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// The header of a group, with the layout of Zutto's `MachineHeader`.
struct DemoHeader: View {
    let item: DemoItem

    var body: some View {
        HStack(spacing: 4) {
            Text(item.name)
                .lineLimit(1)

            if item.isConnecting {
                ProgressView()
                    .controlSize(.mini)
            }

            if item.hasWarning {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.yellow)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
        .contentShape(.rect)
    }
}

#Preview {
    DemoHeader(item: DemoItem(id: "a", kind: .group, name: "This Mac"))
        .frame(width: 220)
}
