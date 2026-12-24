//
//  MachineIcon.swift
//  Zutto
//

import SwiftUI

/// What a machine runs, on a small tile, with a dot at its corner that says how it stands.
struct MachineIcon: View {
    let kind: RemoteMachineKind
    let dot: ListedMachine.Dot?

    static let size: CGFloat = 28

    private static let dotSize: CGFloat = 8

    var body: some View {
        glyph
            .foregroundStyle(.secondary)
            .frame(width: Self.size, height: Self.size)
            .background(.quaternary, in: .rect(cornerRadius: 7))
            .overlay(alignment: .topTrailing) {
                if let color {
                    Circle()
                        .fill(color)
                        .frame(width: Self.dotSize, height: Self.dotSize)
                        .offset(x: 2, y: -2)
                }
            }
    }

    @ViewBuilder private var glyph: some View {
        switch kind {
        case .mac:
            Image(systemName: "desktopcomputer")
                .font(.system(size: 14))

        // Where it comes from is in `linux-logo-NOTICE.txt`.
        case .linux:
            Image("LinuxLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 21, height: 21)
        }
    }

    private var color: Color? {
        switch dot {
        case .connected: .green
        case .problem: .orange
        case .off: .gray
        case nil: nil
        }
    }
}

#Preview {
    HStack {
        MachineIcon(kind: .mac, dot: .connected)
        MachineIcon(kind: .linux, dot: .problem)
        MachineIcon(kind: .linux, dot: .off)
        MachineIcon(kind: .linux, dot: nil)
    }
    .padding()
}
