//
//  ConfigFailureAlert.swift
//  Zutto
//

import SwiftUI

/// Says why Zutto's config could not be opened for editing, or changed.
struct ConfigFailureAlert: ViewModifier {
    var title: LocalizedStringResource = "The config was not opened"

    /// Why it could not, or `nil` while nothing failed.
    @Binding var failure: String?

    func body(content: Content) -> some View {
        content
            .alert(Text(title), isPresented: $failure.isPresent, presenting: failure) { _ in
                Button("OK") {}
            } message: { failure in
                Text(failure)
            }
    }
}

#Preview {
    Color.clear
        .frame(width: 420, height: 300)
        .modifier(ConfigFailureAlert(failure: .constant(ConfigFileError.noEditor.message)))
}
