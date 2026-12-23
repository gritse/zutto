//
//  FontPicker.swift
//  Zutto
//

import SwiftUI

/// The terminal's font: a button that shows it, and opens the list to choose another
/// from. The one that comes with Zutto is the first of them.
struct FontPicker: View {
    /// What VoiceOver calls it: the row's label.
    let label: LocalizedStringResource

    /// The fonts the Mac has.
    let installed: [String]

    /// The font the config names, or `nil` for the one that comes with Zutto.
    @Binding var font: String?

    @State private var isOpen = false

    private static let own = String(localized: "JetBrains Mono, Zutto’s own")

    private var names: [String] {
        [Self.own] + installed.filter { $0 != Config.bundledFontFamily }
    }

    /// The name chosen in the list, which closes with it.
    private var choice: Binding<String?> {
        Binding {
            font ?? Self.own
        } set: { name in
            guard let name else {
                return
            }

            font = name == Self.own ? nil : name
            isOpen = false
        }
    }

    var body: some View {
        Button {
            isOpen = true
        } label: {
            // As wide for every name, so that the list beside it stays where it is.
            HStack {
                Text(font ?? Self.own)
                    .lineLimit(1)

                Spacer()

                Image(systemName: "chevron.up.chevron.down")
                    .imageScale(.small)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 220)
        }
        .accessibilityLabel(Text(label))
        .accessibilityValue(font ?? Self.own)
        .popover(isPresented: $isOpen, arrowEdge: .trailing) {
            NameList(names: names, choice: choice)
        }
    }
}

#Preview {
    FontPicker(label: "Font:", installed: ["Menlo", "Monaco"], font: .constant("Berkeley Mono"))
        .padding()
}
