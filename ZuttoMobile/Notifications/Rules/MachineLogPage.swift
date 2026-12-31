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

    /// The lines as they are shown, made anew only when there are others or a tab has another name.
    @State private var days: [LogLine.Day] = []

    var body: some View {
        let log = store.notifications.logs[id]
        let source = Source(lines: log?.lines ?? [], tabs: tabs)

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

                if let problem = log?.problem, !source.lines.isEmpty {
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
            if let problem = log?.problem, source.lines.isEmpty {
                ContentUnavailableView {
                    Label("No Log", systemImage: "text.alignleft")
                } description: {
                    Text(problem.text)
                }
            } else if log?.state == .loaded, source.lines.isEmpty {
                ContentUnavailableView("Nothing Written Down Yet", systemImage: "text.alignleft")
            } else if log?.state == .loading, source.lines.isEmpty {
                ProgressView()
            }
        }
        .navigationTitle(Text(verbatim: name))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                // As the machine wrote them: a line on the page has the name of its tab, and what is
                // copied to be passed on has none.
                Button("Copy", systemImage: "document.on.document") { UIPasteboard.general.string = source.lines.joined(separator: "\n") }
                    .disabled(source.lines.isEmpty)

                Button("Load Again", systemImage: "arrow.clockwise") { store.loadNotificationLog(from: id) }
                    .disabled(log?.state == .loading)
            }
        }
        .onAppear { store.loadNotificationLog(from: id) }
        .onChange(of: source, initial: true) { days = LogLine.days(of: source.lines, tabs: source.tabs) }
    }

    /// What the lines on the page are made of.
    private struct Source: Equatable {
        let lines: [String]
        let tabs: [String: String]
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
