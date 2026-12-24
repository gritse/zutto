//
//  MachinesGroup.swift
//  Zutto
//

import SwiftUI

/// The machines of the Machines pane in one rounded group, as high as its rows up to a limit,
/// from which on it scrolls. A row is dragged to another place.
///
/// Not a `List`, which has insets and lines of its own that change with its scroller.
struct MachinesGroup: View {
    let machines: [ListedMachine]

    /// The machine added last, to be scrolled to once it is in the list.
    var added: ListedMachine.ID?

    /// Puts a machine before another, or after the last.
    let move: (ListedMachine.ID, ListedMachine.ID?) -> Void

    let send: (ListedMachineAction, ListedMachine) -> Void

    /// The machine one of whose buttons has the keyboard.
    @FocusState private var focused: ListedMachine.ID?

    /// With half a row to see that there are more.
    private static let rowsInSight = 6.5

    private static let cornerRadius: CGFloat = 12

    var body: some View {
        Group {
            if machines.isEmpty {
                Text("No machines yet.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: ListedMachineRow.height)
            } else {
                rows
                    .frame(height: ListedMachineRow.height * min(CGFloat(machines.count), Self.rowsInSight))
            }
        }
        .background(.quinary, in: .rect(cornerRadius: Self.cornerRadius))
        .clipShape(.rect(cornerRadius: Self.cornerRadius))
    }

    private var rows: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(machines) { listed in
                        ListedMachineRow(listed: listed) { action in
                            send(action, listed)
                        }
                        .focused($focused, equals: listed.id)
                        .overlay(alignment: .bottom) {
                            if listed.id != machines.last?.id {
                                Divider()
                                    // As faint as in System Settings.
                                    .opacity(0.5)
                                    .padding(.leading, ListedMachineRow.textInset)
                                    .padding(.trailing, ListedMachineRow.inset)
                            }
                        }
                    }
                    .reorderable()
                }
                .reorderContainer(for: ListedMachine.self) { difference in
                    guard let moved = difference.sources.first else {
                        return
                    }

                    switch difference.destination.position {
                    case .before(let target): move(moved, target)
                    case .end: move(moved, nil)
                    }
                }
            }
            // The keys go through every row, and then on, also through those out of sight.
            .focusSection()
            .onChange(of: focused) { _, focused in
                if let focused {
                    reader.scrollTo(focused)
                }
            }
            .onChange(of: machines.last?.id) { _, last in
                if let last, last == added {
                    reader.scrollTo(last)
                }
            }
        }
    }
}

#Preview("Machines") {
    MachinesGroup(machines: ListedMachine.samples, move: { _, _ in }, send: { _, _ in })
        .frame(width: 640)
        .padding()
}

#Preview("None") {
    MachinesGroup(machines: [], move: { _, _ in }, send: { _, _ in })
        .frame(width: 640)
        .padding()
}
