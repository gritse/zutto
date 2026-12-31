//
//  SecondsPicker.swift
//  Zutto
//

#if DEBUG

import SwiftUI

/// Chooses a time. One that is not among the choices, as another app may have written it, is
/// there beside them.
struct SecondsPicker: View {
    static let short = [0, 5, 10, 20, 30, 60, 120, 300, 600, 1_800, 3_600]
    static let long = [30, 60, 120, 300, 600, 900, 1_800, 3_600]

    @Binding var seconds: Int
    let choices: [Int]

    /// What 0 is called where it means that there is no end.
    var unlimited: LocalizedStringResource?

    var body: some View {
        RuleMenu(choice: $seconds, text: chosen) {
            if let unlimited {
                Text(unlimited).tag(0)
            }

            ForEach(Self.all(choices, with: seconds, hasUnlimited: unlimited != nil), id: \.self) {
                Text(verbatim: Self.text($0)).tag($0)
            }
        }
    }

    private var chosen: Text {
        if let unlimited, seconds == 0 {
            return Text(unlimited)
        }

        return Text(verbatim: Self.text(seconds))
    }

    static func all(_ choices: [Int], with seconds: Int, hasUnlimited: Bool) -> [Int] {
        choices.contains(seconds) || (seconds == 0 && hasUnlimited) ? choices : (choices + [seconds]).sorted()
    }

    static func text(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
    }
}

#endif
