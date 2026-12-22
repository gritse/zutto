//
//  WindowSizeControl.swift
//  Zutto
//

import SwiftUI

/// The size the window opens at, in columns and rows, while the box is ticked. The two
/// count only together: ticking the box gives both, and clearing it takes both out.
struct WindowSizeControl: View {
    @Binding var isGiven: Bool
    @Binding var columns: Double
    @Binding var rows: Double

    var body: some View {
        VStack(alignment: .leading) {
            Toggle("Always open at this size", isOn: $isGiven)

            if isGiven {
                HStack {
                    NumberField(label: "Columns", number: $columns)
                    Text("columns by")
                    NumberField(label: "Rows", number: $rows)
                    Text("rows")
                }
            }
        }
    }
}

#Preview {
    WindowSizeControl(isGiven: .constant(true), columns: .constant(80), rows: .constant(24))
        .padding()
}
