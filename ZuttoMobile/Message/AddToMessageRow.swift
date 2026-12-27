//
//  AddToMessageRow.swift
//  Zutto
//

import SwiftUI

/// One way to a picture or a file.
struct AddToMessageRow: View {
    let title: LocalizedStringKey
    let symbol: String
    let open: () -> Void

    var body: some View {
        Button { open() } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 19))
                    .foregroundStyle(.tint)
                    .frame(width: 28)

                Text(title)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    AddToMessageRow(title: "Camera", symbol: "camera") {}
}
