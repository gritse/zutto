//
//  PhoneKeyLine.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// Where this phone stands with its key, in a line.
struct PhoneKeyLine: View {
    let key: PhoneKey

    var body: some View {
        // `PhoneKey` is a closed enum: every case is listed.
        switch key {
        case .making:
            Text("This phone's key is being made")

        case .ready(let line):
            Text("This phone's key: " + line)
                .font(.footnote)
                .lineLimit(2)

        case .unusable:
            Text("This phone's key cannot be used")
        }
    }
}
