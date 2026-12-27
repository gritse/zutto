//
//  DraftAttachment.swift
//  Zutto
//

import UIKit
import ZuttoEngine

/// A picture or a file of a message that is not sent yet.
struct DraftAttachment: Identifiable, Equatable {
    enum State: Equatable {
        /// It is being read, and made into what is sent.
        case preparing

        case ready(MessageAttachment)
    }

    let id: UUID

    /// What it is called, for a file, whose square shows it.
    var name = ""

    var state = State.preparing

    /// A small picture of it, for a picture.
    var preview: UIImage?

    var ready: MessageAttachment? {
        if case .ready(let attachment) = state {
            attachment
        } else {
            nil
        }
    }
}
