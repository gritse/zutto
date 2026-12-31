//
//  RuleRow.swift
//  Zutto
//

#if DEBUG

import SwiftUI

/// A rule: a short name, what it means behind an (i), and what is chosen. The three are in one
/// line where they fit, and the choice below the name where the text is too large for that.
struct RuleRow<Control: View>: View {
    let title: LocalizedStringResource
    let explanation: LocalizedStringResource

    /// Whether it is not as usual, which a dot says.
    var isChanged = false

    /// What the control needs above and below it where it stands below the name: a switch, whose
    /// own height is more than its row gives it.
    var roomBelow: CGFloat = 0

    @ViewBuilder let control: Control

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                name.fixedSize()
                Spacer(minLength: 8)
                control.fixedSize()
            }

            VStack(alignment: .leading, spacing: 12) {
                name
                control.padding(.vertical, roomBelow)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .labelsHidden()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(title))
    }

    private var name: some View {
        HStack(spacing: 6) {
            Text(title)
            RuleInfo(title: title, explanation: explanation)

            if isChanged {
                ChangedMark()
            }
        }
    }
}

#Preview {
    Form {
        RuleRow(title: "Has to Last", explanation: "Nothing comes for what is over sooner.") {
            Text(verbatim: "10 sec")
        }
    }
}

#endif
