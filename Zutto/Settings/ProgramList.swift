//
//  ProgramList.swift
//  Zutto
//

import SwiftUI

/// The programs that come back with their tabs, as a list of System Settings has its
/// rows: one name a row, every row as high as the others, in a rounded group that always
/// has room for a few of them, so that a name added or removed moves nothing, and
/// scrolls beyond that. Under the rows, `+` opens a field for a name and `−` removes the
/// selected one, as Delete does.
///
/// A `List`, where the Machines pane's group (`MachinesGroup`) is none: its rows are
/// names alone, with no control of their own, so that the list's selection, its arrow
/// keys, Delete, scrolling to a row and what VoiceOver says of rows are all it needs,
/// and the insets and lines a list has of its own are set here once, for rows of one
/// height.
struct ProgramList: View {
    @Binding var names: [String]

    @State private var selection: String?
    @State private var isAdding = false

    /// How far the rows are scrolled.
    @State private var scrolled: CGFloat = 0

    /// Whether the list has the keyboard, which it is given with a name that was
    /// added, so that the arrows and Delete work at once.
    @FocusState private var hasKeyboard: Bool

    static let rowHeight: CGFloat = 28

    /// The rows the group has room for, whether there are that many or not.
    static let rowsInSight: CGFloat = 4

    static let width: CGFloat = 260

    /// From the group's edge to a name, and to the first button's symbol.
    static let inset: CGFloat = 12

    /// What a plain list puts before and after a row by itself (macOS 27.2).
    private static let listInset: CGFloat = 8

    /// What the group keeps above itself, so that it is as far from the box above it
    /// as two boxes are from each other.
    private static let gapAbove: CGFloat = 3

    /// Where the first row's text has its baseline, from the top of the rows: measured
    /// in a picture, as a list says no baseline of its rows (macOS 27.2).
    private static let firstBaseline: CGFloat = rowHeight / 2 + 5

    private static let barHeight: CGFloat = 24
    private static let buttonWidth: CGFloat = 24
    private static let cornerRadius: CGFloat = 12

    var body: some View {
        VStack(spacing: 0) {
            rows
                .frame(height: Self.rowHeight * Self.rowsInSight)

            Divider()
                // As faint as in System Settings.
                .opacity(0.5)

            buttons
                .frame(height: Self.barHeight)
        }
        .frame(width: Self.width)
        .background(.quinary, in: .rect(cornerRadius: Self.cornerRadius))
        .clipShape(.rect(cornerRadius: Self.cornerRadius))
        .padding(.top, Self.gapAbove)
        // The label beside the list stands at its first row, with names in it or without.
        .alignmentGuide(.firstTextBaseline) { _ in Self.gapAbove + Self.firstBaseline }
        .onChange(of: names) { _, names in
            if let selection, !names.contains(selection) {
                self.selection = nil
            }
        }
    }

    /// The names, or words in their place: no list while there is nothing in it, as
    /// an empty one would still be a stop for the Tab key, with nothing to show that
    /// it has the keyboard.
    @ViewBuilder private var rows: some View {
        if names.isEmpty {
            Text("No programs")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            list
        }
    }

    private var list: some View {
        ScrollViewReader { reader in
            List(names, id: \.self, selection: $selection) { name in
                Text(name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, minHeight: Self.rowHeight, maxHeight: Self.rowHeight, alignment: .leading)
                    .overlay(alignment: .top) {
                        // Above a row and not under it, so that the last row in sight
                        // has none on the group's own line under the rows.
                        if hasLineAbove(name) {
                            Divider()
                                // As faint as in System Settings.
                                .opacity(0.5)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 0, leading: Self.inset - Self.listInset, bottom: 0, trailing: Self.inset - Self.listInset))
                    .listRowSeparator(.hidden)
                    .help(name)
                    .accessibilityAction(named: "Remove") {
                        remove(name)
                    }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, Self.rowHeight)
            .onDeleteCommand(perform: removeSelected)
            .accessibilityLabel("Programs")
            .focused($hasKeyboard)
            .onScrollGeometryChange(for: CGFloat.self, of: \.contentOffset.y) { _, offset in
                scrolled = offset
            }
            // At first too: the list is made when the first names are added.
            .onChange(of: names.last, initial: true) { _, last in
                if let last, last == selection {
                    reader.scrollTo(last)
                }
            }
        }
    }

    private var buttons: some View {
        HStack(spacing: 0) {
            Button {
                isAdding = true
            } label: {
                Image(systemName: "plus")
                    .frame(width: Self.buttonWidth, height: Self.barHeight)
                    .contentShape(.rect)
            }
            .help("Add a program")
            .accessibilityLabel("Add Program")
            .popover(isPresented: $isAdding, arrowEdge: .bottom) {
                ProgramNameField(listed: names, add: add) {
                    isAdding = false
                }
                // Not the system's, which what lies behind it shines through.
                .presentationBackground(Color(nsColor: .windowBackgroundColor))
            }

            Divider()
                .frame(height: Self.barHeight / 2)

            Button(action: removeSelected) {
                Image(systemName: "minus")
                    .frame(width: Self.buttonWidth, height: Self.barHeight)
                    .contentShape(.rect)
            }
            .disabled(selection == nil)
            .help("Remove the selected program")
            .accessibilityLabel(selection.map { String(localized: "Remove \($0)") } ?? String(localized: "Remove Program"))

            Spacer(minLength: 0)
        }
        .buttonStyle(.borderless)
        .padding(.leading, Self.inset - (Self.buttonWidth - 12) / 2)
    }

    /// Whether a row has a line above it: every row but the first, none that would
    /// lie on the selection's colour, above the selected row or under it, and none
    /// on the first or the last point of the rows in sight, wherever they are
    /// scrolled to, where it would lie on the group's own edge or line.
    private func hasLineAbove(_ name: String) -> Bool {
        guard let index = names.firstIndex(of: name), index > 0 else {
            return false
        }

        let top = CGFloat(index) * Self.rowHeight - scrolled
        let isAtAnEdge = abs(top) < 1 || abs(top - Self.rowHeight * Self.rowsInSight + 1) < 1

        return name != selection && names[index - 1] != selection && !isAtAnEdge
    }

    private func add(_ typed: [String]) {
        let added = ProgramEntry.added(typed, to: names)

        isAdding = false

        guard !added.isEmpty else {
            return
        }

        names += added

        // Only once the list has them: a change the config did not take leaves it as
        // it was, which the window says.
        guard added.allSatisfy(names.contains) else {
            return
        }

        selection = added.last
        hasKeyboard = true

        AccessibilityNotification.Announcement(String(localized: "Added \(added.formatted(.list(type: .and)))")).post()
    }

    private func removeSelected() {
        if let selection {
            remove(selection)
        }
    }

    private func remove(_ name: String) {
        let left = ProgramEntry.list(names, without: name)

        names = left.names

        // Only once the list has let it go, as with a name that was added.
        guard !names.contains(name) else {
            return
        }

        selection = left.selection

        AccessibilityNotification.Announcement(String(localized: "Removed \(name)")).post()
    }
}

#Preview("None") {
    @Previewable @State var names: [String] = []

    ProgramList(names: $names)
        .padding()
}

#Preview("One") {
    @Previewable @State var names = ["lazygit"]

    ProgramList(names: $names)
        .padding()
}

#Preview("Four") {
    @Previewable @State var names = ["lazygit", "btop", "htop", "ncdu"]

    ProgramList(names: $names)
        .padding()
}

#Preview("Ten") {
    @Previewable @State var names = ["lazygit", "btop", "htop", "ncdu", "k9s", "nvim", "tig", "ranger", "yazi", "tui.py"]

    ProgramList(names: $names)
        .padding()
}

#Preview("The longest name") {
    @Previewable @State var names = ["lazygit", String(repeating: "a-program-with-a-long-name.", count: 3).prefix(64).description]

    ProgramList(names: $names)
        .padding()
}

#Preview("Dark") {
    @Previewable @State var names = ["lazygit", "btop"]

    ProgramList(names: $names)
        .padding()
        .preferredColorScheme(.dark)
}

#Preview("Beside its label") {
    @Previewable @State var names = ["lazygit", "btop"]

    Form {
        Toggle("Bring Claude Code sessions back in their tabs", isOn: .constant(true))

        LabeledContent("Also bring back:") {
            ProgramList(names: $names)
        }
    }
    .formStyle(.columns)
    .padding()
}
