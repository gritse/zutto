//
//  SoonButton.swift
//  SidebarOutlineDemo
//

import SwiftUI

/// Does something two seconds after its click, so that a drag or a rename can be under way
/// by then.
struct SoonButton: View {
    let title: LocalizedStringKey
    let action: () -> Void

    @State private var isWaiting = false

    var body: some View {
        Button(title) {
            isWaiting = true
        }
        .disabled(isWaiting)
        .task(id: isWaiting) {
            guard isWaiting else {
                return
            }

            try? await Task.sleep(for: .seconds(2))
            action()
            isWaiting = false
        }
    }
}

#Preview {
    SoonButton(title: "Remove w2 Soon") {}
        .padding()
}
