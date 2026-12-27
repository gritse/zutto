//
//  MachineStatusRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Said of a machine that is not connected, first in its section: a tap opens what can
/// be done about it.
struct MachineStatusRow: View {
    let notice: ConnectionNotice
    let open: () -> Void

    var body: some View {
        Button { open() } label: {
            HStack(spacing: 12) {
                MachineRowSymbol(look: notice.look)
                    .frame(minWidth: 28)
                    .accessibilityHidden(true)

                Text(notice.look == .problem ? notice.text ?? notice.title : notice.title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    List {
        MachineStatusRow(notice: ConnectionNotice(.troubled(Trouble(.noAnswer)))) {}
        MachineStatusRow(notice: ConnectionNotice(.connecting(.reaching))) {}
    }
}
