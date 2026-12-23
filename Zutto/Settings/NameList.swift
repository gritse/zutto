//
//  NameList.swift
//  Zutto
//

import SwiftUI

/// A long list of names to choose one from, with a field that narrows it down: Return
/// takes the first name that is left. The arrow keys go through the names. It is what a
/// popover shows.
struct NameList: View {
    let names: [String]

    /// The name chosen so far.
    let chosen: String

    /// Takes the name that is chosen now, and whether the person is done with the list: they
    /// clicked the name or pressed Return, and did not come to it with the arrow keys.
    let choose: (_ name: String, _ isDone: Bool) -> Void

    /// The person pressed Escape.
    let cancel: () -> Void

    @State private var filter = ""
    @State private var selection: String?

    private var found: [String] { SettingsChoices.names(names, with: filter) }

    init(names: [String], chosen: String, choose: @escaping (_ name: String, _ isDone: Bool) -> Void, cancel: @escaping () -> Void) {
        self.names = names
        self.chosen = chosen
        self.choose = choose
        self.cancel = cancel

        _selection = State(initialValue: chosen)
    }

    var body: some View {
        VStack(spacing: 8) {
            TextField("Filter", text: $filter)
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    if !filter.isEmpty, let first = found.first {
                        choose(first, true)
                    }
                }

            ScrollViewReader { scroll in
                List(found, id: \.self, selection: $selection) { name in
                    // The list keeps a click for itself, but for a button's.
                    Button {
                        choose(name, true)
                    } label: {
                        Text(name)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                .onAppear {
                    scroll.scrollTo(chosen, anchor: .center)
                }
                .onChange(of: selection) { _, name in
                    if let name {
                        choose(name, false)
                    }
                }
                .onKeyPress(.return) {
                    guard let selection else {
                        return .ignored
                    }

                    choose(selection, true)

                    return .handled
                }
            }
        }
        .padding(12)
        .frame(width: 280, height: 360)
        .onExitCommand(perform: cancel)
    }
}

#Preview {
    NameList(names: ["Menlo", "Monaco"], chosen: "Menlo") { _, _ in } cancel: {}
}
