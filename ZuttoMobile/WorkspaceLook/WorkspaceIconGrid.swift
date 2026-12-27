//
//  WorkspaceIconGrid.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// The icons a workspace can have, the ones the Mac offers.
struct WorkspaceIconGrid: View {
    let chosen: String?
    let color: Color
    let choose: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 8)], spacing: 8) {
            ForEach(Workspace.icons, id: \.self) { icon in
                WorkspaceIconButton(icon: icon, color: color, isChosen: icon == chosen) { choose(icon) }
            }
        }
    }
}

#Preview {
    ScrollView {
        WorkspaceIconGrid(chosen: "hammer", color: .orange) { _ in }
            .padding()
    }
}
