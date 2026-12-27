//
//  WorkspaceIconSheet.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The icons a workspace can have, the ones the Mac offers. A tap chooses one and
/// closes the sheet.
struct WorkspaceIconSheet: View {
    @Environment(\.dismiss) private var dismiss

    /// The icon the person gave it, or `nil` for the one it has by itself.
    let chosen: String?

    let color: Color
    let choose: (String?) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                WorkspaceIconGrid(chosen: chosen, color: color) { finish(with: $0) }
                    .padding()
            }
            .navigationTitle("Icon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }

                ToolbarItem(placement: .primaryAction) {
                    Button("Default") { finish(with: nil) }
                        .disabled(chosen == nil)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .holdsFailures()
    }

    private func finish(with icon: String?) {
        choose(icon)
        dismiss()
    }
}

#Preview {
    WorkspaceIconSheet(chosen: "hammer", color: .orange) { _ in }
}
