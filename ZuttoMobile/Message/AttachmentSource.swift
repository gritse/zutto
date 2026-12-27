//
//  AttachmentSource.swift
//  Zutto
//

import PhotosUI
import SwiftUI

/// Where a picture or a file of a message comes from.
enum AttachmentSource: Sendable {
    case library(PhotosPickerItem)
    case file(URL)
    case camera(Data)

    /// What it is called while it is being read.
    var name: String {
        switch self {
        case .library, .camera: ""
        case .file(let url): url.lastPathComponent
        }
    }
}
