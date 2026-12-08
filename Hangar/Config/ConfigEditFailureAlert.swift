//
//  ConfigEditFailureAlert.swift
//  Hangar
//

import SwiftUI

/// Says why Hangar's config could not be opened for editing.
struct ConfigEditFailureAlert: ViewModifier {
    /// Why it could not, or `nil` while nothing failed.
    @Binding var failure: String?

    func body(content: Content) -> some View {
        content
            .alert("The config was not opened", isPresented: $failure.isPresent, presenting: failure) { _ in
                Button("OK") {}
            } message: { failure in
                Text(failure)
            }
    }
}

#Preview {
    Color.clear
        .frame(width: 420, height: 300)
        .modifier(ConfigEditFailureAlert(failure: .constant(ConfigFileError.noEditor.message)))
}
