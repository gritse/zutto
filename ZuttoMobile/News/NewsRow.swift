//
//  NewsRow.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// A tab that wants something of the person: its name, where it is, and for how long.
struct NewsRow: View {
    let title: String
    let place: String
    let icon: ListRowIcon
    let since: Date?
    let open: () -> Void

    var body: some View {
        Button { open() } label: {
            HStack(spacing: 12) {
                ListRowIconView(icon: icon)

                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .lineLimit(1)

                    Text(verbatim: place)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let since {
                    TimelineView(.everyMinute) { timeline in
                        // The timeline says the minute that began, which is before a wait
                        // that began in it.
                        Text(verbatim: WaitingTime.text(since: since, now: max(timeline.date, .now)))
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .contentShape(.rect)
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    List {
        NewsRow(title: "claude", place: "Storefront · Workshop", icon: .claude(ClaudeLogo.clay), since: .now - 240) {}
        NewsRow(title: "pytest", place: "Payments API", icon: .symbol("shippingbox", .green), since: nil) {}
    }
}
