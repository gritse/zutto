//
//  NewsFilterButton.swift
//  Zutto
//

import SwiftUI

/// Shows only what wants something of the person, as Mail's filter shows only what was not
/// read: lit while it is on, with what the list is filtered by beside it.
struct NewsFilterButton: View {
    @Binding var isOn: Bool

    var body: some View {
        Button { toggle() } label: {
            HStack(spacing: 10) {
                Image(systemName: "line.3.horizontal.decrease")
                    .foregroundStyle(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    .frame(width: 36, height: 36)
                    .background {
                        if isOn {
                            Circle()
                                .fill(.tint)
                        }
                    }

                if isOn {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Filtered by:")
                            .foregroundStyle(.primary)

                        Text("Needs Attention")
                            .foregroundStyle(.tint)
                    }
                    .font(.caption.weight(.semibold))
                    .fixedSize()
                    .padding(.trailing, 8)
                }
            }
            .contentShape(.rect)
        }
        .accessibilityLabel(Text("Filter"))
        .accessibilityValue(isOn ? Text("Needs Attention") : Text("Off"))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func toggle() {
        withAnimation {
            isOn.toggle()
        }
    }
}

#Preview {
    @Previewable @State var isOn = true

    NavigationStack {
        Text("List")
            .toolbar {
                ToolbarItem(placement: .bottomBar) {
                    NewsFilterButton(isOn: $isOn)
                }

                ToolbarSpacer(.flexible, placement: .bottomBar)
            }
    }
}
