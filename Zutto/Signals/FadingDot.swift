//
//  FadingDot.swift
//  Zutto
//

import SwiftUI
import ZuttoClient

/// Hosts a `FadingDotView`, a signal's symbol that fades out and in at no cost to the app.
struct FadingDot: NSViewRepresentable {
    let signal: TabSignal

    func makeNSView(context: Context) -> FadingDotView {
        FadingDotView(rootView: SignalSymbol(signal: signal))
    }

    func updateNSView(_ view: FadingDotView, context: Context) {
        view.rootView = SignalSymbol(signal: signal)
    }
}

#Preview {
    FadingDot(signal: .working)
        .padding()
}
