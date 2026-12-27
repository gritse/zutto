//
//  CameraPickerCoordinator.swift
//  Zutto
//

import UIKit

/// Hears what the system's camera says.
final class CameraPickerCoordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    private let onDone: (Data?) -> Void

    init(onDone: @escaping (Data?) -> Void) {
        self.onDone = onDone
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        onDone((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.92))
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        onDone(nil)
    }
}
