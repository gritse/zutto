//
//  ShortcutRecorder.swift
//  Zutto
//

import SwiftUI

/// Hosts a `ShortcutRecorderButton`: it shows the keys of a command, and reports those
/// that are pressed once it was clicked. SwiftUI has nothing that sees a key before the
/// menu does.
struct ShortcutRecorder: NSViewRepresentable {
    /// The command the keys are for.
    let title: LocalizedStringResource
    let stroke: KeyStroke?

    /// Told the keys that were pressed, or `nil` to take them away.
    let record: (KeyStroke?) -> Void

    func makeNSView(context: Context) -> ShortcutRecorderButton {
        ShortcutRecorderButton()
    }

    func updateNSView(_ button: ShortcutRecorderButton, context: Context) {
        button.stroke = stroke
        button.record = record
        button.setAccessibilityLabel(String(localized: "Keys for \(String(localized: title))"))
    }
}

#Preview {
    ShortcutRecorder(title: "New Tab", stroke: KeyStroke(.character("t"), modifiers: .command)) { _ in }
        .padding()
}
