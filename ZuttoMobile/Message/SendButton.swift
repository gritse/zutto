//
//  SendButton.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Sends the message; while its files are on their way, a ring that fills, with what stops
/// them.
struct SendButton: View {
    /// The room around it in the field, and how high another button is there with the same room in a field of one line.
    static let inset: CGFloat = 6
    static let height: CGFloat = 36

    let sending: MessageSending?
    let isEnabled: Bool
    let send: () -> Void
    let stop: () -> Void

    private var isUnderWay: Bool {
        sending?.isUnderWay == true
    }

    var body: some View {
        Button { isUnderWay ? stop() : send() } label: {
            Group {
                if isUnderWay {
                    ring
                } else {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(.tint, in: .circle)
                        .opacity(isEnabled ? 1 : 0.4)
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityShowsLargeContentViewer()
        // What is being pasted cannot be stopped any more.
        .disabled(isUnderWay ? sending == .pasting : !isEnabled)
        .accessibilityLabel(isUnderWay ? Text("Stop Sending") : Text("Send"))
        .accessibilityValue(isUnderWay ? Text(sending?.progress ?? 0, format: .percent.precision(.fractionLength(0))) : Text(""))
    }

    private var ring: some View {
        ZStack {
            Circle()
                .stroke(.fill, lineWidth: 3)

            Circle()
                .trim(from: 0, to: max(sending?.progress ?? 0, 0.03))
                .stroke(.tint, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.2), value: sending)

            RoundedRectangle(cornerRadius: 2.5)
                .fill(.tint)
                .frame(width: 10, height: 10)
        }
        .frame(width: 29, height: 29)
    }
}

#Preview {
    HStack {
        SendButton(sending: nil, isEnabled: true) {} stop: {}
        SendButton(sending: nil, isEnabled: false) {} stop: {}
        SendButton(sending: .uploading(file: 1, of: 3, part: 0.4), isEnabled: true) {} stop: {}
    }
}
