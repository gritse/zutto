//
//  FontListControl.swift
//  Zutto
//

import SwiftUI

/// The fonts in the order they are tried, dragged or moved into another one, with
/// buttons to add and to remove.
struct FontListControl: View {
    /// The fonts the Mac has.
    let installed: [String]
    @Binding var fonts: [String]

    @State private var selection: String?
    @State private var isAdding = false

    /// The font chosen in the list to add from.
    @State private var added: String?

    private var list: FontList { FontList(fonts: fonts, installed: installed) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            List(selection: $selection) {
                ForEach(fonts, id: \.self) { font in
                    HStack {
                        Text(font)

                        if list.isMissing(font) {
                            Text("not installed")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .onMove { fonts.move(fromOffsets: $0, toOffset: $1) }
            }
            .frame(width: 280, height: 84)
            .overlay {
                if fonts.isEmpty {
                    Text("JetBrains Mono, Zutto’s own")
                        .foregroundStyle(.secondary)
                }
            }
            .border(.separator)

            HStack(spacing: 2) {
                button("Add a Font", symbol: "plus") {
                    isAdding = true
                }
                .popover(isPresented: $isAdding, arrowEdge: .bottom) {
                    NameList(names: installed, choice: $added)
                }

                button("Remove the Font", symbol: "minus") {
                    fonts = selection.map(list.removing) ?? fonts
                    selection = nil
                }
                .disabled(selection == nil)

                moveButton("Move the Font Up", symbol: "chevron.up", by: -1)
                moveButton("Move the Font Down", symbol: "chevron.down", by: 1)
            }
        }
        .onChange(of: added) { _, font in
            guard let font else {
                return
            }

            fonts = list.adding(font)
            added = nil
            isAdding = false
        }
    }

    private func moveButton(_ title: LocalizedStringKey, symbol: String, by step: Int) -> some View {
        button(title, symbol: symbol) {
            fonts = list.moving(selection, by: step) ?? fonts
        }
        .disabled(list.moving(selection, by: step) == nil)
    }

    /// The symbols are not equally tall, and the buttons are to be.
    private func button(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .frame(width: 12, height: 12)
        }
        .help(title)
    }
}

#Preview {
    FontListControl(installed: ["Menlo", "Monaco"], fonts: .constant(["Menlo", "Berkeley Mono"]))
        .padding()
}
