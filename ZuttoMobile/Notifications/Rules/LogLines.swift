//
//  LogLines.swift
//  Zutto
//

#if DEBUG

import SwiftUI
import ZuttoEngine

/// The lines of a machine's log under their days, which begin at the newest, at the end. All of
/// them are laid out at once, as they are no more than 200: a lazy stack guesses how high those
/// are that it has not shown, and ends beside the end.
struct LogLines: View {
    let days: [LogLine.Day]
    let problem: NotificationLog.Problem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(days) { day in
                    if let date = day.date {
                        Text(verbatim: date)
                            .font(.headline)
                            .padding(.top, 8)
                    }

                    ForEach(day.lines) { LogLineRow(line: $0) }
                }

                if let problem {
                    Label {
                        Text(problem.text)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.bottom)
        }
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
    }
}

#endif
