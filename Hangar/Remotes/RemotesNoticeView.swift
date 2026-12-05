//
//  RemotesNoticeView.swift
//  Hangar
//

import SwiftUI

/// What is wrong with `remotes.json`, spelled out: why it could not be read, and what
/// was left out of it. It is what the notice button's popover shows.
struct RemotesNoticeView: View {
    let notice: RemotesNotice

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let failure = notice.failure {
                Text(failure)
                Text("The machines that were read before are still in use.")
                    .foregroundStyle(.secondary)
            }

            if !notice.ignored.isEmpty {
                Text("Ignored in remotes.json:")
                    .font(.headline)

                ForEach(notice.ignored, id: \.self) { line in
                    Text(line)
                }
            }

            Text("Reload Configuration reads the file again.")
                .foregroundStyle(.secondary)
        }
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 360, alignment: .leading)
        .padding()
    }
}

#Preview("A file that cannot be read") {
    RemotesNoticeView(notice: RemotesNotice(failure: "remotes.json could not be read: Unexpected character 'm' around line 3, column 5."))
}

#Preview("Parts left out") {
    RemotesNoticeView(notice: RemotesNotice(ignored: [
        "a second machine named \"Playground\"",
        "the machine \"Attic\", whose destination starts with \"-\" and would be an option to ssh",
    ]))
}
