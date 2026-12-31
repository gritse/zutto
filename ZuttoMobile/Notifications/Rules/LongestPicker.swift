//
//  LongestPicker.swift
//  Zutto
//

#if DEBUG

import SwiftUI

/// Chooses for how long a notification waits at most, or that there is no such time.
struct LongestPicker: View {
    @Binding var seconds: Int?

    /// No limit has a value that no time has, as 0 is one here: it does not wait at all.
    private static let choices = [0, 60, 300, 900, 1_800, 3_600, 14_400, 86_400]

    var body: some View {
        RuleMenu(choice: $seconds, text: seconds.map { Text(verbatim: SecondsPicker.text($0)) } ?? Text("No Limit")) {
            Text("No Limit").tag(Int?.none)

            ForEach(SecondsPicker.all(Self.choices, with: seconds ?? 0, hasUnlimited: false), id: \.self) {
                Text(verbatim: SecondsPicker.text($0)).tag(Int?.some($0))
            }
        }
    }
}

#endif
