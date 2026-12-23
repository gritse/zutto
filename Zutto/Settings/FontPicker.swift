//
//  FontPicker.swift
//  Zutto
//

import SwiftUI

/// The terminal's font: one of those the Mac has, or the one that comes with Zutto, which is
/// the first of the list.
struct FontPicker: View {
    /// What VoiceOver calls it: the row's label.
    let label: LocalizedStringResource

    /// The fonts the Mac has.
    let installed: [String]

    /// The font the config names, or `nil` for the one that comes with Zutto.
    @Binding var font: String?

    private static let own = String(localized: "JetBrains Mono, Zutto’s own")

    var body: some View {
        NamePicker(
            label: label,
            names: [Self.own] + installed.filter { $0 != Config.bundledFontFamily },
            chosen: font ?? Self.own,
            staysOpen: false
        ) { name in
            font = name == Self.own ? nil : name
        }
    }
}

#Preview {
    FontPicker(label: "Font:", installed: ["Menlo", "Monaco"], font: .constant("Berkeley Mono"))
        .padding()
}
