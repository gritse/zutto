//
//  NamePicker.swift
//  Zutto
//

import SwiftUI

/// A button that shows the name chosen, and opens a long list to choose another one from.
struct NamePicker: View {
    /// What VoiceOver calls it: the row's label.
    let label: LocalizedStringResource

    let names: [String]
    let chosen: String

    /// Whether the arrow keys go from one name to the next with the list open, each chosen as
    /// it is reached. Otherwise the list closes with the first.
    let staysOpen: Bool

    let choose: (String) -> Void

    /// Told when the list opens, and when Escape closed it.
    var opened: () -> Void = {}
    var cancelled: () -> Void = {}

    @State private var isOpen = false

    var body: some View {
        Button {
            opened()
            isOpen = true
        } label: {
            // As wide for every name, so that the list beside it stays where it is.
            HStack {
                Text(chosen)
                    .lineLimit(1)

                Spacer()

                Image(systemName: "chevron.up.chevron.down")
                    .imageScale(.small)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 220)
        }
        .accessibilityLabel(Text(label))
        .accessibilityValue(chosen)
        .popover(isPresented: $isOpen, arrowEdge: .trailing) {
            NameList(names: names, chosen: chosen) { name, isDone in
                choose(name)
                isOpen = staysOpen && !isDone
            } cancel: {
                cancelled()
                isOpen = false
            }
        }
    }
}

#Preview {
    NamePicker(label: "Font:", names: ["Menlo", "Monaco"], chosen: "Berkeley Mono", staysOpen: false) { _ in }
        .padding()
}
