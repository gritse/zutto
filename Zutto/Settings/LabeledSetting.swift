//
//  LabeledSetting.swift
//  Zutto
//

import SwiftUI

/// What every setting's row has around its control: the label, the explanation, a button
/// that takes the setting out of the config while it is in it, and a warning while the
/// config gives it a value Zutto cannot read.
struct LabeledSetting<Control: View>: View {
    let label: LocalizedStringResource?
    let explanation: LocalizedStringResource?

    /// The value that cannot be read, or `nil`.
    let unreadable: String?

    /// Whether the config gives the setting.
    let isSet: Bool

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

                    if isSet {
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
                    if let unreadable {
                        Label("The config says “\(unreadable)”, which Zutto cannot read. Zutto’s own value counts.", systemImage: "exclamationmark.triangle")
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
            }
        }
    }
}

#Preview {
    Form {
        LabeledSetting(label: "Sessions:", explanation: "Zutto Agent holds them.", unreadable: "flase", isSet: true, reset: {}) {
            Toggle("Keep tabs running", isOn: .constant(true))
        }
    }
    .formStyle(.columns)
    .padding()
}
