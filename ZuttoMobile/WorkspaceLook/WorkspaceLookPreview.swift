//
//  WorkspaceLookPreview.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// How the workspace will look, large, over a field for its name.
struct WorkspaceLookPreview: View {
    @Binding var draft: WorkspaceDraft

    /// What it is called without a name.
    let prompt: String

    let runsClaudeCode: Bool

    var body: some View {
        VStack(spacing: 20) {
            ZStack {
                if showsClaude {
                    ClaudeLogo(color: color)
                } else {
                    Image(systemName: draft.icon ?? "terminal")
                        .foregroundStyle(color)
                        .accessibilityHidden(true)
                }
            }
            .font(.system(size: 40))
            .frame(width: 88, height: 88)
            .background(color.opacity(0.15), in: .circle)

            TextField(text: $draft.name, prompt: Text(verbatim: prompt)) {
                Text("Name")
            }
            // A field in a form is called after its prompt otherwise, the name it has now.
            .accessibilityLabel(Text("Name"))
            .font(.title3.bold())
            .multilineTextAlignment(.center)
            .submitLabel(.done)
            .padding(12)
            .background(.fill.tertiary, in: .rect(cornerRadius: 12))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var color: Color {
        draft.color?.color ?? (showsClaude ? ClaudeLogo.clay : .accentColor)
    }

    private var showsClaude: Bool {
        draft.icon == nil && runsClaudeCode
    }
}

#Preview {
    let store = ZuttoStore.preview()

    Form {
        if let workspace = store.machines[0].workspaces?.first {
            WorkspaceLookPreview(draft: .constant(WorkspaceDraft(workspace)), prompt: "make", runsClaudeCode: false)
        }
    }
}
