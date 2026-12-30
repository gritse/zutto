//
//  NotifyingMachineRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A machine that tells this phone what happens on it, or why it does not, and a button to see
/// that a notification arrives.
struct NotifyingMachineRow: View {
    @Environment(\.dynamicTypeSize) private var textSize

    let machine: NotifyingMachine
    let test: () -> Void

    var body: some View {
        // The largest text leaves no room beside the button.
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout())

        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: machine.name)

                Text(machine.text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if let said = machine.said {
                    Text(verbatim: said)
                        .font(.footnote.monospaced())
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            if machine.hasTest {
                Button("Test") { test() }
                    .buttonStyle(.borderless)
                    .disabled(!machine.canTest)
                    .accessibilityLabel("Test \(machine.name)")
                    .accessibilityHint("Has it send a notification")
            }
        }
        .onChange(of: machine.test) {
            if machine.test != nil {
                AccessibilityNotification.Announcement(String(localized: machine.text)).post()
            }
        }
    }
}

#Preview {
    let id = Machine.ID(rawValue: "1")

    Form {
        NotifyingMachineRow(machine: NotifyingMachine(id: id, name: "Studio", state: .on, canTest: true)) {}
        NotifyingMachineRow(machine: NotifyingMachine(id: id, name: "Laptop", state: .atNextConnection)) {}
        NotifyingMachineRow(machine: NotifyingMachine(id: id, name: "Workshop", state: .tooOld)) {}
        NotifyingMachineRow(machine: NotifyingMachine(id: id, name: "Attic", state: .notOn(said: "16 phones are told already"))) {}
        NotifyingMachineRow(machine: NotifyingMachine(id: id, name: "Studio", state: .on, test: .sent)) {}
    }
}
