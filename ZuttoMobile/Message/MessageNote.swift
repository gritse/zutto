//
//  MessageNote.swift
//  Zutto
//

import Foundation

/// What is said over a message that is being written, one thing at a time, until it is
/// changed.
enum MessageNote: Equatable {
    case mayNotHaveArrived
    case notSent(LocalizedStringResource)

    /// In a shell nothing is run that the person did not run.
    case pastedWithoutReturn

    case tooMany
    case tooLarge

    /// It was added as a file, which is sent as it is.
    case pictureTooLarge
    case unreadable

    /// Why a file is not in the message.
    init(_ error: any Error) {
        switch error as? AttachmentMaker.Trouble {
        case .tooLarge: self = .tooLarge
        case .pictureTooLarge: self = .pictureTooLarge
        case .unreadable, nil: self = .unreadable
        }
    }

    var text: LocalizedStringResource {
        switch self {
        case .mayNotHaveArrived: "This may not have arrived."
        case .notSent(let reason): reason
        case .pastedWithoutReturn: "Pasted. Press Return in the terminal to run it."
        case .tooMany: "A message takes up to 10 files."
        case .tooLarge: "Files can have up to 16 MB."
        case .pictureTooLarge: "Files can have up to 16 MB. A picture added from your photos is made smaller."
        case .unreadable: "A file could not be read."
        }
    }

    var isWarning: Bool {
        self != .pastedWithoutReturn
    }
}
