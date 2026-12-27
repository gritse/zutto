//
//  NewsFilterButton.swift
//  Zutto
//

import SwiftUI

/// Shows only what wants something of the person, as Mail's filter shows only what was not
/// read: lit while it is on, with what the list is filtered by beside it, which opens what
/// can be added.
struct NewsFilterButton: View {
    @Binding var filter: NewsFilter

    var body: some View {
        HStack(spacing: 10) {
            Button { toggle() } label: {
                Image(systemName: "line.3.horizontal.decrease")
                    .foregroundStyle(filter.isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    .frame(width: 36, height: 36)
                    .background {
                        if filter.isOn {
                            Circle()
                                .fill(.tint)
                        }
                    }
                    .contentShape(.rect)
            }
            .accessibilityLabel(Text("Filter"))
            .accessibilityValue(filter.isOn ? Text("On") : Text("Off"))

            if filter.isOn {
                options
            }
        }
    }

    private var options: some View {
        Menu {
            Section("Also Show") {
                Toggle("Working", isOn: $filter.showsWorking.animation())
                Toggle("Idle", isOn: $filter.showsIdle.animation())
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text("Filtered by:")
                    .foregroundStyle(Color.primary)

                HStack(spacing: 3) {
                    Text(verbatim: filter.words)
                        .lineLimit(1)

                    Image(systemName: "chevron.down")
                        .imageScale(.small)
                }
                .foregroundStyle(.tint)
            }
            .font(.caption.weight(.semibold))
            .padding(.trailing, 8)
            .contentShape(.rect)
        }
        // Both can be chosen without opening it again.
        .menuActionDismissBehavior(.disabled)
        .accessibilityLabel(Text("Filtered by"))
        .accessibilityValue(Text(verbatim: filter.words))
    }

    private func toggle() {
        withAnimation {
            filter.isOn.toggle()
        }
    }
}

#Preview {
    @Previewable @State var filter = NewsFilter(isOn: true, showsWorking: true)

    NavigationStack {
        Text("List")
            .toolbar {
                ToolbarItem(placement: .bottomBar) {
                    NewsFilterButton(filter: $filter)
                }

                ToolbarSpacer(.flexible, placement: .bottomBar)
            }
    }
}
