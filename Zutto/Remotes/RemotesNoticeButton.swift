//
//  RemotesNoticeButton.swift
//  Zutto
//

import SwiftUI

/// The warning at the bottom of the sidebar that is there while something is wrong
/// with `remotes.json`. A click shows what.
struct RemotesNoticeButton: View {
    let notice: RemotesNotice

    @State private var isShowingDetails = false

    var body: some View {
        Button {
            isShowingDetails = true
        } label: {
            Label("Problems in remotes.json", systemImage: "exclamationmark.triangle")
                .labelStyle(.iconOnly)
                .foregroundStyle(.yellow)
                .padding(10)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .help("Problems in remotes.json")
        .popover(isPresented: $isShowingDetails, arrowEdge: .top) {
            RemotesNoticeView(notice: notice)
                .frame(width: 360, alignment: .leading)
                .padding()
        }
    }
}

#Preview {
    RemotesNoticeButton(notice: RemotesNotice(ignored: ["a second machine named \"Playground\""]))
        .padding()
}
