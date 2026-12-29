//
//  DirectoryChooser.swift
//  Zutto
//

import SwiftUI
import UniformTypeIdentifiers

/// The system's panel for a directory on this Mac, as a sheet of the window, for a new
/// workspace to start in.
struct DirectoryChooser: ViewModifier {
    @Binding var isPresented: Bool

    /// Called with the path of the directory the person chose.
    let picked: (String) -> Void

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: [.folder]) { result in
                if case .success(let directory) = result {
                    picked(directory.path(percentEncoded: false))
                }
            }
            .fileDialogConfirmationLabel("New Workspace")
            // The panel opens where it was left, whatever other panels of the app did.
            .fileDialogCustomizationID("recent-directories")
    }
}

#Preview {
    Color.clear
        .frame(width: 420, height: 300)
        .modifier(DirectoryChooser(isPresented: .constant(false)) { _ in })
}
