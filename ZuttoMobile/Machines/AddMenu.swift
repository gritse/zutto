//
//  AddMenu.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// What can be added to the list: a workspace or a folder, on one of the machines, or a machine while there is none.
struct AddMenu: View {
    let machines: [Machine]
    let add: () -> Void
    let makeWorkspace: (Machine) -> Void

    /// `nil` where a new folder would not be seen.
    let makeFolder: ((Machine) -> Void)?

    var body: some View {
        if machines.isEmpty {
            Button("Add Machine", systemImage: "plus") { add() }
        } else {
            Menu("Add", systemImage: "plus") {
                AddMenuChoice(title: "New Workspace", symbol: "terminal", machines: machines, make: makeWorkspace)

                if let makeFolder {
                    AddMenuChoice(title: "New Folder", symbol: "folder.badge.plus", machines: machines, make: makeFolder)
                }
            }
            // The list's order: a menu that opens upwards turns its items around otherwise.
            .menuOrder(.fixed)
        }
    }
}

#Preview {
    AddMenu(machines: ZuttoStore.preview(.troubles).machines, add: {}, makeWorkspace: { _ in }, makeFolder: { _ in })
}
