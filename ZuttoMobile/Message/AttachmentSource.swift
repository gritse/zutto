//
//  AttachmentSource.swift
//  Zutto
//

import PhotosUI
import SwiftUI
import UIKit

/// Where a picture or a file of a message comes from.
enum AttachmentSource: Sendable {
    case library(PhotosPickerItem)
    case file(URL)
    case camera(UIImage)

    /// Which photo of the library it is; `nil` for anything else.
    var photo: String? {
        switch self {
        case .library(let item): item.itemIdentifier
        case .file, .camera: nil
        }
    }

    /// What it is called while it is being read.
    var name: String {
        switch self {
        case .library, .camera: ""
        case .file(let url): url.lastPathComponent
        }
    }
}
