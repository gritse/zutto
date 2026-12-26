//
//  ConnectionNoticeSection.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Where the connection stands, large and without a box around it, with the machine's
/// own words under it where it said any.
struct ConnectionNoticeSection: View {
    let notice: ConnectionNotice
    let said: String?

    var body: some View {
        Section {
            VStack(spacing: 12) {
                ConnectionNoticeSymbol(look: notice.look)
                    .frame(height: 56)
                    .accessibilityHidden(true)

                Text(notice.title)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)

                if let text = notice.text {
                    Text(text)
                        .foregroundStyle(.secondary)
                }

                if let said {
                    Text(verbatim: said)
                        .font(.footnote.monospaced())
                        .foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
        }
        .listRowBackground(Color.clear)
        .onChange(of: notice) {
            AccessibilityNotification.Announcement(String(localized: notice.title)).post()
        }
    }
}

#Preview("Connected") {
    Form {
        ConnectionNoticeSection(notice: ConnectionNotice(.connected), said: nil)
    }
}
