//
//  TroubleActionsSection.swift
//  Zutto
//

import SwiftUI
import UIKit
import ZuttoEngine

/// What the person can do about a trouble. A trouble about which nothing can be done
/// here has no section.
struct TroubleActionsSection: View {
    @Environment(\.openURL) private var openURL

    let trouble: Trouble
    let tryAgain: () -> Void
    let edit: () -> Void

    var body: some View {
        if trouble.offersTryAgain || trouble.offersEditing {
            Section {
                if trouble.remedy == .openSettings {
                    Button("Open Settings", systemImage: "gear") { openSettings() }
                }

                if trouble.offersTryAgain {
                    Button("Try Again", systemImage: "arrow.clockwise") { tryAgain() }
                }

                if trouble.offersEditing {
                    Button("Edit Details", systemImage: "pencil") { edit() }
                }
            } footer: {
                if trouble.isTriedAgain {
                    Text("Zutto also keeps trying by itself.")
                }
            }
        }
    }

    private func openSettings() {
        if let settings = URL(string: UIApplication.openSettingsURLString) {
            openURL(settings)
        }
    }
}

#Preview {
    Form {
        TroubleActionsSection(trouble: Trouble(.unknownName, isTriedAgain: true), tryAgain: {}, edit: {})
    }
}
