//
//  PaletteWells.swift
//  Zutto
//

import SwiftUI

/// The 16 ANSI colours: the 8 normal ones above the 8 bright ones. The menu of a well
/// takes its colour out of the config.
struct PaletteWells: View {
    /// Whether the config gives the colour.
    let isSet: (Int) -> Bool
    let color: (Int) -> Binding<Color>
    let reset: (Int) -> Void

    private static let columns = 8

    var body: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(0..<2, id: \.self) { row in
                GridRow {
                    ForEach(0..<Self.columns, id: \.self) { column in
                        let index = row * Self.columns + column

                        ColorPicker("Color \(index)", selection: color(index), supportsOpacity: false)
                            .labelsHidden()
                            .wellBaseline()
                            .help("Color \(index)")
                            .contextMenu {
                                Button("Take Out of the Config") {
                                    reset(index)
                                }
                                .disabled(!isSet(index))
                            }
                    }
                }
            }
        }
    }
}

#Preview {
    PaletteWells(isSet: { $0 == 1 }, color: { _ in .constant(.red) }, reset: { _ in })
        .padding()
}
