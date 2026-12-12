//
//  ClipboardAsk.swift
//  Zutto
//

/// What a program in a tab asked of the clipboard through OSC 52, as its terminal view
/// reports it. The view answers nothing and writes nothing itself: the window decides.
nonisolated enum ClipboardAsk: Equatable, Sendable {
    /// It asked for the clipboard's text (`OSC 52 ; <selection> ; ?`), naming a
    /// selection a terminal has (`ClipboardSelection`), which the reply repeats.
    case read(selection: String)

    /// It asked to replace the clipboard's text with this.
    case write(String)

    var kind: ClipboardKind {
        switch self {
        case .read: .read
        case .write: .write
        }
    }
}
