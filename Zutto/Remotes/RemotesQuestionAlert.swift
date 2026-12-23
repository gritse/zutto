//
//  RemotesQuestionAlert.swift
//  Zutto
//

import SwiftUI

/// Asks before a change of the list of machines that takes something away.
struct RemotesQuestionAlert: ViewModifier {
    @Binding var question: RemotesQuestion?
    let accept: () -> Void

    /// Called when the person says no.
    var decline: (RemotesQuestion) -> Void = { _ in }

    func body(content: Content) -> some View {
        content
            .alert(question?.title ?? "", isPresented: $question.isPresent, presenting: question) { question in
                Button(question.confirmTitle, role: .destructive, action: accept)

                Button("Cancel", role: .cancel) {
                    decline(question)
                }
            } message: { question in
                Text(question.message)
            }
    }
}

#Preview {
    Color.clear
        .frame(width: 420, height: 300)
        .modifier(RemotesQuestionAlert(
            question: .constant(RemotesQuestion(edit: .remove("Playground"), machine: .sample(), endsAtLogout: true, isInSettings: true)),
            accept: {}
        ))
}
