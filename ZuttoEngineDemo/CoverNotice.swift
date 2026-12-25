//
//  CoverNotice.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// The button that goes with what covers a terminal, when one does.
struct CoverNotice: View {
    /// What the person asks for.
    enum Action {
        case tryAgain, showHere, startAgain, dealWithDoubt
    }

    let cover: TerminalCover?
    let send: (Action) -> Void

    var body: some View {
        HStack {
            // `TerminalCover` is a closed enum: every case is listed.
            switch cover {
            case nil, .gone, .opening(isSlow: false), .reconnecting(nil):
                EmptyView()

            case .opening(isSlow: true), .reconnecting:
                Button("Try Again") {
                    send(.tryAgain)
                }

            case .shownElsewhere:
                Button("Show It Here") {
                    send(.showHere)
                }

            case .ended:
                Button("Start Again") {
                    send(.startAgain)
                }

            case .failed(let failure):
                if failure.canTryAgain {
                    Button("Try Again") {
                        send(.tryAgain)
                    }
                }
            }

            Spacer()

            Button("Clear Doubt") {
                send(.dealWithDoubt)
            }
        }
        .buttonStyle(.bordered)
        .font(.caption)
        .padding(.horizontal, 8)
    }
}

#Preview {
    CoverNotice(cover: .shownElsewhere) { _ in }
}
