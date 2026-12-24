//
//  ListedMachineRow.swift
//  Zutto
//

import SwiftUI

/// One machine of the Machines pane, as a list of System Settings has its rows: every row is
/// as high as the others, whatever there is to say. What is too long for it is one click away.
struct ListedMachineRow: View {
    let listed: ListedMachine

    let send: (ListedMachineAction) -> Void

    static let height: CGFloat = 50

    /// From the group's edge to the icon, and from the last button to the other edge.
    static let inset: CGFloat = 12

    private static let spacing: CGFloat = 12

    private static let infoSize: CGFloat = 16

    /// Where the names begin, and the lines between the rows with them.
    static let textInset = inset + MachineIcon.size + spacing

    var body: some View {
        HStack(spacing: Self.spacing) {
            HStack(spacing: Self.spacing) {
                MachineIcon(kind: listed.machine.kind, dot: listed.dot)
                    .help(listed.standing)
                    .accessibilityElement()
                    .accessibilityAddTraits(.isImage)
                    .accessibilityLabel(listed.machine.kind == .mac ? "Mac" : "Linux")
                    .accessibilityValue(listed.standing)

                lines
            }
            .opacity(listed.machine.isEnabled ? 1 : 0.5)

            Spacer(minLength: 0)

            if listed.needsConnecting {
                Button("Reconnect") {
                    send(.reconnect)
                }
                .controlSize(.small)
            }

            Button {
                send(.showDetails)
            } label: {
                Image(systemName: "info.circle")
                    .font(.system(size: Self.infoSize))
                    .foregroundStyle(.secondary)
                    // The symbol has room beside its circle, which is to end at the inset.
                    .frame(width: Self.infoSize)
                    // A click beside the circle counts too.
                    .padding(6)
                    .contentShape(.rect)
                    .padding(-6)
            }
            .buttonStyle(.plain)
            .help("Details")
            .accessibilityLabel("Details of \(listed.machine.name)")
        }
        .padding(.horizontal, Self.inset)
        .frame(height: Self.height)
        .contentShape(.rect)
        .onTapGesture(count: 2) {
            send(.showDetails)
        }
        .contextMenu {
            ListedMachineMenu(listed: listed, send: send)
        }
    }

    /// The name, and under it where the machine is reached and what there is to say in short.
    /// The destination gives way when it is tight.
    private var lines: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(listed.machine.name)
                .lineLimit(1)
                .frame(height: 16)
                .help(listed.machine.name)
                .accessibilityActions { moves }

            HStack(spacing: 0) {
                Text(listed.machine.destination.text)
                    .lineLimit(1)
                    .help(listed.machine.destination.text)

                if let aside = listed.aside {
                    Text(" · ")
                        .fixedSize()
                        .accessibilityHidden(true)

                    self.aside(aside)
                        .fixedSize()
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(height: 14)
        }
    }

    @ViewBuilder private func aside(_ aside: ListedMachine.Aside) -> some View {
        switch aside {
        case .words(let words):
            Text(words)

        case .problem(let remark):
            ShortTextButton(text: remark.text) { close in
                MachineRemarkView(listed: listed, remark: remark) { action in
                    close()
                    send(action)
                }
            }
        }
    }

    // Declared in the reverse of the order VoiceOver lists them in (`FolderAccessibilityActions`).
    @ViewBuilder private var moves: some View {
        if listed.canMoveDown {
            Button("Move Down") {
                send(.moveDown)
            }
        }

        if listed.canMoveUp {
            Button("Move Up") {
                send(.moveUp)
            }
        }
    }
}

#Preview {
    MachinesGroup(machines: ListedMachine.samples, move: { _, _ in }, send: { _, _ in })
        .frame(width: 640)
        .padding()
}
