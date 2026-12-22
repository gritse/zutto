//
//  FontListControl.swift
//  Zutto
//

import SwiftUI

/// The fonts in the order they are tried, dragged into another one, with buttons to add
/// and to remove.
struct FontListControl: View {
    /// The fonts the Mac has.
    let installed: [String]
    @Binding var fonts: [String]

    @State private var selection: String?
    @State private var isAdding = false

    /// The font chosen in the list to add from.
    @State private var added: String?

    /// The two symbols are not equally tall, and the buttons are to be.
    private static func icon(_ symbol: String, for title: LocalizedStringKey) -> some View {
        Label(title, systemImage: symbol)
            .frame(width: 12, height: 12)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            List(selection: $selection) {
                ForEach(fonts, id: \.self) { font in
                    HStack {
                        Text(font)

                        if !installed.isEmpty, !installed.contains(font) {
                            Text("not installed")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .onMove { fonts.move(fromOffsets: $0, toOffset: $1) }
            }
            .frame(width: 280, height: 84)
            .border(.separator)

            HStack(spacing: 2) {
                Button {
                    isAdding = true
                } label: {
                    Self.icon("plus", for: "Add a Font")
                }
                .popover(isPresented: $isAdding, arrowEdge: .bottom) {
                    NameList(names: installed, choice: $added)
                }

                Button {
                    fonts.removeAll { $0 == selection }
                    selection = nil
                } label: {
                    Self.icon("minus", for: "Remove the Font")
                }
                .disabled(selection == nil)
            }
            .labelStyle(.iconOnly)
        }
        .onChange(of: added) { _, font in
            guard let font else {
                return
            }

            if !fonts.contains(font) {
                fonts.append(font)
            }

            added = nil
            isAdding = false
        }
    }
}

#Preview {
    FontListControl(installed: ["Menlo", "Monaco"], fonts: .constant(["Menlo", "Berkeley Mono"]))
        .padding()
}
