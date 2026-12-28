//
//  CameraPicker.swift
//  Zutto
//

import SwiftUI
import UIKit

/// The system's camera, for one photo.
struct CameraPicker: UIViewControllerRepresentable {
    static var isAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    /// Called once, with the photo as the camera hands it out, or `nil` when none was taken.
    let onDone: (UIImage?) -> Void

    func makeCoordinator() -> CameraPickerCoordinator {
        CameraPickerCoordinator(onDone: onDone)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()

        picker.sourceType = .camera
        picker.delegate = context.coordinator

        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}
}
