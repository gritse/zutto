//
//  TroubleSection.swift
//  ZuttoEngineDemo
//

import SwiftUI
import UIKit
import ZuttoEngine

/// What is wrong with a machine, in the engine's own sentence, and the button for
/// what the person can do about it.
struct TroubleSection: View {
    @Environment(\.openURL) private var openURL

    let trouble: Trouble
    let tryAgain: () -> Void
    let edit: () -> Void

    var body: some View {
        Section("Trouble") {
            Text(trouble.explanation)
                .accessibilityIdentifier("trouble")

            LabeledContent("Kind", value: trouble.kind.rawValue)
            LabeledContent("Failed at", value: trouble.stage.words)

            LabeledContent("Tried again", value: trouble.isTriedAgain ? "by itself" : "when you ask")
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("tried again")

            if let said = trouble.said {
                LabeledContent("The machine said", value: said)
            }

            // `Remedy` grows: what this app does not know has no button.
            switch trouble.remedy {
            case .tryAgain:
                Button("Try Again", action: tryAgain)

            case .openSettings:
                Button("Open Settings") {
                    if let settings = URL(string: UIApplication.openSettingsURLString) {
                        openURL(settings)
                    }
                }

            case .editMachine:
                Button("Edit the Machine…", action: edit)

            case .compareHostKey:
                Text("Compare the host key below.")
                    .foregroundStyle(.secondary)

            case .showPhoneKey:
                NavigationLink("Show This Phone's Key", value: Route.phoneKey)

            case .updateThere:
                Text("Install or update Zutto on the machine, then try again.")
                    .foregroundStyle(.secondary)

                Button("Try Again", action: tryAgain)

            case .updateThisApp:
                Text("Update this app.")
                    .foregroundStyle(.secondary)

            default:
                EmptyView()
            }
        }
    }
}
