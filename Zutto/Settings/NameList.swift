//
//  NameList.swift
//  Zutto
//

import SwiftUI

/// A long list of names to choose one from, with a field that narrows it down. It is
/// what a popover shows.
struct NameList: View {
    let names: [String]
    @Binding var choice: String?

    @State private var filter = ""

    var body: some View {
        VStack(spacing: 8) {
            TextField("Filter", text: $filter)
                .textFieldStyle(.roundedBorder)

            ScrollViewReader { scroll in
                List(SettingsChoices.names(names, with: filter), id: \.self, selection: $choice) { name in
                    Text(name)
                }
                .onAppear {
                    if let choice {
                        scroll.scrollTo(choice, anchor: .center)
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 280, height: 360)
    }
}

#Preview {
    NameList(names: ["Nord", "Xcode Dark", "Xcode Light"], choice: .constant("Nord"))
}
