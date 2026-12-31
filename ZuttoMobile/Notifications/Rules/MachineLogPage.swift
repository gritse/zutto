//
//  MachineLogPage.swift
//  Zutto
//

#if DEBUG

import SwiftUI
import UIKit
import ZuttoEngine

/// The last lines a machine wrote down of why phones were told, or were not, the newest at the
/// end, where it opens.
struct MachineLogPage: View {
    @Environment(ZuttoStore.self) private var store

    let id: Machine.ID
    let name: String

    var body: some View {
        let log = store.notifications.logs[id]
        let days = LogLine.days(of: log?.lines ?? [], tabs: tabs)

        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(days) { day in
                    if let date = day.date {
                        Text(verbatim: date)
                            .font(.headline)
                            .padding(.top, 8)
                    }

                    ForEach(day.lines) { LogLineRow(line: $0) }
                }

                if let problem = log?.problem, !days.isEmpty {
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
        .overlay {
            if let problem = log?.problem, days.isEmpty {
                ContentUnavailableView {
                    Label("No Log", systemImage: "text.alignleft")
                } description: {
                    Text(problem.text)
                }
            } else if log?.state == .loaded, days.isEmpty {
                ContentUnavailableView("Nothing Written Down Yet", systemImage: "text.alignleft")
            } else if log?.state == .loading, days.isEmpty {
                ProgressView()
            }
        }
        .navigationTitle(Text(verbatim: name))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Copy", systemImage: "document.on.document") { UIPasteboard.general.string = (log?.lines ?? []).joined(separator: "\n") }
                    .disabled(log?.lines.isEmpty != false)

                Button("Load Again", systemImage: "arrow.clockwise") { store.loadNotificationLog(from: id) }
                    .disabled(log?.state == .loading)
            }
        }
        .onAppear { store.loadNotificationLog(from: id) }
    }

    /// The names of the machine's tabs by the first letters of their ids, which is all a log has.
    private var tabs: [String: String] {
        let tabs = store.machine(id)?.workspaces?.flatMap(\.tabs) ?? []

        return Dictionary(tabs.map { (LogLine.short($0.id), $0.label) }) { first, _ in first }
    }
}

extension NotificationLog {
    var problem: Problem? {
        if case .failed(let problem) = state {
            return problem
        }

        return nil
    }
}

#Preview {
    @Previewable @State var store = ZuttoStore.preview(.notifications)

    NavigationStack {
        MachineLogPage(id: store.machines[0].id, name: store.machines[0].name)
    }
    .environment(store)
}

#endif
