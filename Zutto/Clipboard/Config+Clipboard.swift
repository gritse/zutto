//
//  Config+Clipboard.swift
//  Zutto
//

nonisolated extension Config {
    /// What a program in a tab gets when it asks for the clipboard's text.
    var clipboardRead: ClipboardAccess {
        access("clipboard-read", byDefault: .ask)
    }

    /// Whether a program in a tab may replace the clipboard's text.
    var clipboardWrite: ClipboardAccess {
        access("clipboard-write", byDefault: .allow)
    }

    private func access(_ key: String, byDefault fallback: ClipboardAccess) -> ClipboardAccess {
        guard let value = string(key) else {
            return fallback
        }

        return ClipboardAccess(rawValue: value.lowercased()) ?? fallback
    }
}
