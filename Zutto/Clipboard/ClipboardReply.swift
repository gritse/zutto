//
//  ClipboardReply.swift
//  Zutto
//

import Foundation
import ZuttoRelay

/// The answer to a program's clipboard read, as a terminal sends it:
/// `OSC 52 ; <selection> ; <the text in base64> ST`, naming the selection the program
/// asked for when it is one a terminal has, and `c` otherwise (`ClipboardSelection`).
/// With no text it is the empty reply, which a program takes as an empty clipboard,
/// and stops waiting.
nonisolated enum ClipboardReply {
    static func with(_ text: String, selection: String = "c") -> String {
        "\u{1B}]52;\(ClipboardSelection.sanitized(selection));\(Data(text.utf8).base64EncodedString())\u{1B}\\"
    }

    static func empty(selection: String = "c") -> String {
        with("", selection: selection)
    }
}
