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

    @FocusState private var hasKeyboard: Bool

    var body: some View {
        Button {
            // Also for a click of the mouse: it comes back here once the popover is closed.
            hasKeyboard = true
            isShowingDetails = true
        } label: {
            Text(text)
                .underline(isUnderPointer)
                // The ring of the keyboard, a little away from the letters.
                .contentShape(.focusEffect, .rect(cornerRadius: 4).inset(by: -2))
        }
        .buttonStyle(.plain)
        .focused($hasKeyboard)
        .pointerStyle(.link)
        .onHover { isUnderPointer = $0 }
        // The system's orange in the dark. That is too pale for small letters on a light
        // ground, where this is a darker one, with a contrast of 4.7 on the grey of a group.
        .foregroundStyle(Color("ProblemText"))
        .background {
            if isShowingDetails {
                closesWithEscape
            }
        }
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

    /// Escape for a popover with nothing in it for the keyboard, which stays with this window
    /// then. One with buttons takes the keyboard, and closes by itself.
    private var closesWithEscape: some View {
        Button("Close") {
            isShowingDetails = false
        }
        .keyboardShortcut(.cancelAction)
        .focusable(false)
        .opacity(0)
        .accessibilityHidden(true)
    }
}

#Preview {
    ShortTextButton(text: "Couldn’t connect") { _ in
        Text("Why it could not.")
    }
    .padding()
}
