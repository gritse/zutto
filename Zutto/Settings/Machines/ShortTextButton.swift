//
//  ShortTextButton.swift
//  Zutto
//

import SwiftUI

/// A few orange words that something is wrong, which a click spells out in a popover.
struct ShortTextButton<Details: View>: View {
    let text: String

    /// What the popover shows. It is handed what closes it.
    @ViewBuilder let details: (@escaping () -> Void) -> Details

    @State private var isShowingDetails = false
    @State private var isUnderPointer = false

    var body: some View {
        Button {
            isShowingDetails = true
        } label: {
            Text(text)
                .underline(isUnderPointer)
                // The ring of the keyboard, a little away from the letters.
                .contentShape(.focusEffect, .rect(cornerRadius: 4).inset(by: -2))
        }
        .buttonStyle(.plain)
        .pointerStyle(.link)
        .onHover { isUnderPointer = $0 }
        // The system's orange in the dark. That is too pale for small letters on a light
        // ground, where this is a darker one, with a contrast of 4.7 on the grey of a group.
        .foregroundStyle(Color("ProblemText"))
        .popover(isPresented: $isShowingDetails, arrowEdge: .bottom) {
            details { isShowingDetails = false }
                // Not the row's small grey letters, which reach in here.
                .font(.body)
                .foregroundStyle(.primary)
                .frame(width: 340, alignment: .leading)
                .padding()
                // Not the system's, which what lies behind it shines through: half over a dark
                // terminal, dark letters could not be read on it.
                .presentationBackground(Color(nsColor: .windowBackgroundColor))
        }
    }
}

#Preview {
    ShortTextButton(text: "Couldn’t connect") { _ in
        Text("Why it could not.")
    }
    .padding()
}
