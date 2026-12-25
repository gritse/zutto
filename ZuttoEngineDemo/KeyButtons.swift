//
//  KeyButtons.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// Two rows of plain buttons that send keys to a terminal.
struct KeyButtons: View {
    @Bindable var terminal: TabTerminal

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Button("esc") { terminal.press(.escape) }.accessibilityIdentifier("key esc")
                Button("tab") { terminal.press(.tab) }.accessibilityIdentifier("key tab")
                Toggle("ctrl", isOn: $terminal.holdsControl).toggleStyle(.button).accessibilityIdentifier("key ctrl")
                Button("^C") { terminal.press(.character("c"), with: .control) }.accessibilityIdentifier("key ^C")
                Button("/") { terminal.type("/") }.accessibilityIdentifier("key /")
                Button("return") { terminal.press(.enter) }.accessibilityIdentifier("key return")
            }

            HStack {
                Button("up") { terminal.press(.up) }.accessibilityIdentifier("key up")
                Button("down") { terminal.press(.down) }.accessibilityIdentifier("key down")
                Button("left") { terminal.press(.left) }.accessibilityIdentifier("key left")
                Button("right") { terminal.press(.right) }.accessibilityIdentifier("key right")
                Button("keyboard") { terminal.isFocused.toggle() }.accessibilityIdentifier("key keyboard")
            }
        }
        .buttonStyle(.bordered)
        .font(.caption)
        .padding(.horizontal, 8)
    }
}
