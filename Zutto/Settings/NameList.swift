//
//  NameList.swift
//  Zutto
//

import SwiftUI

/// A long list of names to choose one from, with a field that narrows it down: Return
/// takes the first name that is left. It is what a popover shows.
struct NameList: View {
    let names: [String]

    /// The name chosen so far.
    let chosen: String

    /// Takes the name that is chosen now.
    let choose: (String) -> Void

    @State private var filter = ""
    @State private var selection: String?

    private var found: [String] { SettingsChoices.names(names, with: filter) }

    init(names: [String], chosen: String, choose: @escaping (String) -> Void) {
        self.names = names
        self.chosen = chosen
        self.choose = choose

        _selection = State(initialValue: chosen)
    }

    var body: some View {
        VStack(spacing: 8) {
            TextField("Filter", text: $filter)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    if !filter.isEmpty, let first = found.first {
                        choose(first)
                    }
                }

            ScrollViewReader { scroll in
                List(found, id: \.self, selection: $selection) { name in
                    Text(name)
                }
                .onAppear {
                    scroll.scrollTo(chosen, anchor: .center)
                }
                .onChange(of: selection) { _, name in
                    if let name {
                        choose(name)
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 280, height: 360)
    }
}

#Preview {
    NameList(names: ["Menlo", "Monaco"], chosen: "Menlo") { _ in }
}
