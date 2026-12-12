//
//  ClipboardSheetItem.swift
//  Zutto
//

import Foundation

/// What the clipboard's sheet is presented from: the question of the tab the window
/// shows, with what the sheet says of it.
///
/// Its id is the tab's question, so that a newer question, or the same tab under the
/// id it moved to, presents the sheet anew: a key on its way to the sheet that went
/// does not decide on other text.
nonisolated struct ClipboardSheetItem: Identifiable, Equatable, Sendable {
    struct ID: Hashable, Sendable {
        let tab: WorkspaceTab.ID
        let number: Int
    }

    /// How many characters of the text the sheet shows at most. The whole text is
    /// what is sent or written.
    static let shownLimit = 20_000

    /// How many characters of the tab's label the heading shows at most: the label
    /// is often the program's own title.
    static let labelLimit = 40

    let tab: WorkspaceTab.ID
    let number: Int
    let kind: ClipboardKind

    /// What the tab is called on screen, its first line cut to `labelLimit`.
    let tabLabel: String

    /// The machine the tab runs on, by its name, or `nil` for this Mac.
    let machine: String?

    /// The text, cut to `shownLimit` characters.
    let shownText: String

    /// How many characters of the text the sheet does not show.
    let notShown: Int

    /// Whether the clipboard marked the text as a password: the sheet hides it until
    /// the person reveals it.
    let isConcealed: Bool

    var id: ID {
        ID(tab: tab, number: number)
    }

    init(tab: WorkspaceTab.ID, question: ClipboardQuestion, tabLabel: String, machine: String?) {
        let text = question.text ?? ""

        self.tab = tab
        number = question.number
        kind = question.kind
        self.tabLabel = Self.shortened(tabLabel)
        self.machine = machine
        shownText = String(text.prefix(Self.shownLimit))
        notShown = max(text.count - Self.shownLimit, 0)
        isConcealed = question.isConcealed
    }

    /// The label's first line, cut to `labelLimit` characters with an ellipsis.
    static func shortened(_ label: String) -> String {
        let line = label.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""

        guard line.count > labelLimit else {
            return line
        }

        return String(line.prefix(labelLimit - 1)) + "…"
    }

    /// What says that the text is hidden, with how long it is.
    var concealedText: String {
        String(localized: "Hidden: it is marked as a password (\(shownText.count + notShown) characters).")
    }

    /// The sheet's heading: who asks, and for what.
    var title: String {
        switch (kind, machine) {
        case (.read, nil):
            String(localized: "A program in “\(tabLabel)” wants to read the clipboard. This is what it would get.")

        case (.read, let machine?):
            String(localized: "A program in “\(tabLabel)” on \(machine) wants to read the clipboard. This is what it would get.")

        case (.write, nil):
            String(localized: "A program in “\(tabLabel)” wants to replace the clipboard with this.")

        case (.write, let machine?):
            String(localized: "A program in “\(tabLabel)” on \(machine) wants to replace the clipboard with this.")
        }
    }

    /// What says that the text goes on, or `nil` when the sheet shows all of it.
    var moreText: String? {
        notShown > 0 ? String(localized: "and \(notShown) more characters") : nil
    }
}
