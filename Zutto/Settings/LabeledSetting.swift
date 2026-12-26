//
//  LabeledSetting.swift
//  Zutto
//

import SwiftUI

/// What every setting's row has around its control: the label, the explanation, a button
/// that takes the setting out of the config while it is changed there, and a warning while
/// the config gives it a value Zutto cannot use.
struct LabeledSetting<Control: View>: View {
    let label: LocalizedStringResource?
    let explanation: LocalizedStringResource?

    /// What is wrong with the value the config gives, or `nil`.
    let warning: LocalizedStringResource?

    /// Whether the config gives the setting another value than it has without it.
    let isChanged: Bool

    let reset: () -> Void

    @ViewBuilder let control: Control

    /// How often the setting was reset here: a number that was typed and not ended goes
    /// with it (`NumberField`).
    @State private var resets = 0

    /// As wide as the texts under a control get before they wrap. The form gives a longer
    /// line its room from the labels, which it then cuts off.
    private static var textWidth: CGFloat { 420 }

    var body: some View {
        LabeledContent {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    control
                        .environment(\.settingResets, resets)

                    if isChanged {
                        Button("Take Out of the Config", systemImage: "arrow.uturn.backward") {
                            resets += 1
                            reset()
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                        .help("Take this out of the config: the theme’s value or Zutto’s own counts then")
                    }
                }

                Group {
                    if let warning {
                        Label {
                            Text(warning)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle")
                        }
                    }

                    if let explanation {
                        Text(explanation)
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.callout)
                .frame(maxWidth: Self.textWidth, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
        } label: {
            if let label {
                Text(label)
            } else {
                // An empty text, not nothing: the form leaves more room under a row whose label
                // is a text, so the rows would not be evenly apart. Not a localized one, which
                // the form gives no room at all while it is empty.
                Text(verbatim: "")
            }
        }
    }
}

#Preview {
    Form {
        LabeledSetting(label: "Sessions:", explanation: "Zutto Agent holds them.", warning: "The config says “flase”, which Zutto cannot read.", isChanged: true, reset: {}) {
            Toggle("Keep tabs running", isOn: .constant(true))
        }
    }
    .formStyle(.columns)
    .padding()
}
