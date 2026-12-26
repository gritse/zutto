//
//  UnusableKeyRow.swift
//  Zutto
//

import SwiftUI

/// Said in place of a key this iPhone cannot use, with the way to another one, which
/// is asked about first: machines that knew the old key do not know the new one.
struct UnusableKeyRow: View {
    let makeNewKey: () -> Void

    @State private var isAsking = false

    var body: some View {
        Label("This iPhone's key cannot be used.", systemImage: "exclamationmark.triangle")

        Button("Make a New Key…") {
            isAsking = true
        }
        .confirmationDialog("Make a new key?", isPresented: $isAsking, titleVisibility: .visible) {
            Button("Make a New Key", role: .destructive) { makeNewKey() }
        } message: {
            Text("Every machine then needs the new key before this iPhone can log in there.")
        }
    }
}

#Preview {
    Form {
        UnusableKeyRow {}
    }
}
