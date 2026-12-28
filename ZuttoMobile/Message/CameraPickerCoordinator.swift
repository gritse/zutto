//
//  CameraPickerCoordinator.swift
//  Zutto
//

import UIKit

/// Hears what the system's camera says.
final class CameraPickerCoordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    private let onDone: (UIImage?) -> Void

    init(onDone: @escaping (UIImage?) -> Void) {
        self.onDone = onDone
    }

    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        onDone(info[.originalImage] as? UIImage)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        onDone(nil)
    }
}
