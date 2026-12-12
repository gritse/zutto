//
//  ClipboardReply.swift
//  Zutto
//

import Foundation

/// The answer to a program's clipboard read, as a terminal sends it:
/// `OSC 52 ; c ; <the text in base64> ST`, always for `c`, whatever selection was asked,
/// as SwiftTerm's view answered. With no text it is the empty reply, which a program
/// takes as an empty clipboard, and stops waiting.
nonisolated enum ClipboardReply {
    static func with(_ text: String) -> String {
        "\u{1B}]52;c;\(Data(text.utf8).base64EncodedString())\u{1B}\\"
    }

    static let empty = with("")
}
