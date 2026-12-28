//
//  MachineFieldsSection.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Where the machine is and who logs in there. Return goes through the fields that
/// have to be typed; the port is filled in and the name can stay empty.
struct MachineFieldsSection: View {
    @Binding var draft: MachineDraft
    let problems: [MachineDraft.Field: MachineDraft.Problem]

    @FocusState private var focus: MachineDraft.Field?

    var body: some View {
        Section {
            MachineFieldRow(title: "Host", prompt: Text(verbatim: "studio.local"), text: $draft.host, problem: shownProblem(of: .host))
                .focused($focus, equals: .host)
                .keyboardType(.URL)
                .submitLabel(.next)
                .onSubmit { focus = .user }

            MachineFieldRow(title: "User", prompt: Text("Your login there"), text: $draft.user, problem: shownProblem(of: .user))
                .focused($focus, equals: .user)
                .submitLabel(.next)
                .onSubmit { focus = .name }

            MachineFieldRow(title: "Port", prompt: Text(verbatim: "22"), text: $draft.port, problem: shownProblem(of: .port), isTypedOver: focus == .port)
                .focused($focus, equals: .port)
                .keyboardType(.numberPad)
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()

        Section {
            MachineFieldRow(title: "Name", prompt: namePrompt, text: $draft.name, problem: shownProblem(of: .name))
                .focused($focus, equals: .name)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
        }
    }

    /// Without a name, the machine is called what its host is.
    private var namePrompt: Text {
        draft.host.isEmpty ? Text("Optional") : Text(verbatim: draft.host)
    }

    /// A field says what is wrong once the person has left it, not at every letter.
    private func shownProblem(of field: MachineDraft.Field) -> MachineDraft.Problem? {
        focus == field ? nil : problems[field]
    }
}

#Preview {
    @Previewable @State var draft = MachineDraft.sampleWithBadHost

    Form {
        MachineFieldsSection(draft: $draft, problems: [.host: .notAHost])
    }
}
