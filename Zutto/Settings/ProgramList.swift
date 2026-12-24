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
struct ProgramList: View {
    @Binding var names: [String]

    @State private var selection: String?
    @State private var isAdding = false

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
        .alignmentGuide(.firstTextBaseline) { _ in Self.gapAbove + Self.rowHeight / 2 + 4 }
        .onChange(of: names) { _, names in
            if let selection, !names.contains(selection) {
                self.selection = nil
            }
        }
    }

    private var rows: some View {
        ScrollViewReader { reader in
            List(names, id: \.self, selection: $selection) { name in
                Text(name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, minHeight: Self.rowHeight, maxHeight: Self.rowHeight, alignment: .leading)
                    .overlay(alignment: .bottom) {
                        // None over the selection's colour.
                        if name != names.last, name != selection {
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
            .overlay {
                if names.isEmpty {
                    Text("No programs")
                        .foregroundStyle(.secondary)
                        .allowsHitTesting(false)
                }
            }
            .onChange(of: names.last) { _, last in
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
            .accessibilityLabel(selection.map { "Remove \($0)" } ?? "Remove Program")

            Spacer(minLength: 0)
        }
        .buttonStyle(.borderless)
        .padding(.leading, Self.inset - (Self.buttonWidth - 12) / 2)
    }

    private func add(_ added: [String]) {
        isAdding = false
        selection = added.last
        names += added

        AccessibilityNotification.Announcement("Added \(added.formatted(.list(type: .and)))").post()
    }

    private func removeSelected() {
        if let selection {
            remove(selection)
        }
    }

    private func remove(_ name: String) {
        let left = ProgramEntry.list(names, without: name)

        selection = left.selection
        names = left.names

        AccessibilityNotification.Announcement("Removed \(name)").post()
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
