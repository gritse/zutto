//
//  MachineDraft.swift
//  Zutto
//

import Foundation

/// What the sheet of a machine has in its fields, and what is wrong with it. It is
/// checked as the file is when it is read, so that nothing is written that would be left
/// out of the list.
nonisolated struct MachineDraft: Identifiable, Equatable, Sendable {
    /// The machine as it was when the sheet came up, but for `follow(isEnabled:)`, or `nil`
    /// for a new one.
    private(set) var original: RemoteMachine?

    /// The names the other machines have.
    let taken: [RemoteMachine.ID]

    var name: String
    var destination: String
    var kind: RemoteMachineKind

    /// Whether Zutto uses the machine. A new one is in use.
    var isEnabled: Bool

    var id: RemoteMachine.ID? { original?.id }

    /// - Parameter machines: The machines of the list.
    init(of original: RemoteMachine? = nil, among machines: [RemoteMachine]) {
        self.original = original
        taken = machines.map(\.id).filter { $0 != original?.id }
        name = original?.name ?? ""
        destination = original?.destination.text ?? ""
        kind = original?.kind ?? .linux
        isEnabled = original?.isEnabled ?? true
    }

    /// What the sheet is called.
    var title: String {
        original?.name ?? String(localized: "New Machine")
    }

    /// Takes over that the machine was switched on or off elsewhere while the sheet is up,
    /// so that the checkbox shows it, and Save goes by it.
    mutating func follow(isEnabled: Bool) {
        guard let original, original.isEnabled != isEnabled else {
            return
        }

        self.original = original.changed(by: MachineChange(isEnabled: isEnabled))
        self.isEnabled = isEnabled
    }

    /// The name as it is kept.
    private var keptName: String {
        RemoteMachineList.name(from: name)
    }

    /// What is wrong with the name, or `nil`. Nothing is wrong with an empty field, which
    /// only has to be filled in.
    var nameProblem: String? {
        guard !name.isEmpty else {
            return nil
        }

        switch RemoteMachineList.rejection(ofName: keptName) {
        case .badCharacterInName:
            return String(localized: "A name can’t contain a line break or a control character.")

        case .some:
            return String(localized: "A name needs at least one visible character.")

        case nil:
            return taken.contains(keptName) ? String(localized: "Another machine is called “\(keptName)”.") : nil
        }
    }

    /// What is wrong with the destination, or `nil`.
    var destinationProblem: String? {
        do {
            _ = try RemoteDestination(destination)

            return nil
        } catch {
            return switch error {
            case .empty: nil
            case .startsWithDash: String(localized: "A destination can’t start with “-”: ssh would read it as an option.")
            case .hasBlankOrControlCharacter where destination.trimmingCharacters(in: .whitespacesAndNewlines).contains(" "):
                String(localized: "A destination can’t contain spaces.")
            case .hasBlankOrControlCharacter: String(localized: "A destination can’t contain blanks or control characters.")
            }
        }
    }

    /// What has to be on a machine of this kind.
    var needs: AttributedString {
        switch kind {
        case .linux:
            let link = String(localized: "releases page")

            return ReleasePage.linked(String(localized: "Needs zutto-session there, of this Zutto’s version, from the \(link)."), on: link)

        case .mac:
            return AttributedString(localized: "Needs Zutto there, opened once, with “Keep tabs running when Zutto quits” on.")
        }
    }

    /// Whether the machine gets another name, which makes it another machine to Zutto.
    var renames: Bool {
        original != nil && !name.isEmpty && nameProblem == nil && keptName != original?.name
    }

    /// Whether the fields say a machine.
    var isComplete: Bool {
        machine != nil
    }

    /// The machine the fields say, or `nil` while something is missing or wrong.
    private var machine: RemoteMachine? {
        guard !name.isEmpty, nameProblem == nil, let destination = try? RemoteDestination(destination) else {
            return nil
        }

        return RemoteMachine(name: keptName, destination: destination, isEnabled: isEnabled, kind: kind)
    }

    /// What to change in the list, with only the fields that say something else than they
    /// did, or `nil` when none does.
    var edit: RemotesEdit? {
        guard let machine else {
            return nil
        }

        guard let original else {
            return .add(machine)
        }

        guard machine != original else {
            return nil
        }

        return .change(original.id, MachineChange(
            name: machine.name == original.name ? nil : machine.name,
            destination: machine.destination == original.destination ? nil : machine.destination,
            kind: machine.kind == original.kind ? nil : machine.kind,
            isEnabled: machine.isEnabled == original.isEnabled ? nil : machine.isEnabled
        ))
    }
}
