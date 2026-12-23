//
//  ClipboardSelection.swift
//  Zutto
//

/// The selection an OSC 52 reply names: what the program asked for when it is one
/// or more of `c`, `p`, `q`, `s` and `0` to `7`, as a program that checks the letter
/// expects, and `c` for anything else. A reply is input to the tab, where a shell
/// may read it, so it never repeats other text a program put there.
public nonisolated enum ClipboardSelection {
    private static let letters = Set("cpqs01234567")

    public static func sanitized(_ selection: String) -> String {
        guard !selection.isEmpty, selection.allSatisfy(letters.contains) else {
            return "c"
        }

        return selection
    }
}
