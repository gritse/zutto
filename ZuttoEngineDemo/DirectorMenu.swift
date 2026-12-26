//
//  DirectorMenu.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// What a made-up store's director can make happen, as a menu: a tab begins to need
/// the person, a machine goes and comes back, another Zutto opens, shows or closes a
/// tab, and the next change is refused. The real store has no director, and no menu.
struct DirectorMenu: View {
    @Environment(ZuttoStore.self) private var store

    var body: some View {
        if let director = store.director {
            Menu("Happen") {
                let machine = store.machines.first
                let workspace = machine?.workspaces?.first
                let tab = workspace?.tabs.last

                if let tab {
                    Button("A Tab Needs You") {
                        director.set(.needsYou, of: tab.id)
                    }

                    Button("Another Zutto Shows a Tab") {
                        director.showElsewhere(tab.id)
                    }

                    Button("Another Zutto Closes a Tab") {
                        director.close(tab.id)
                    }

                    Button("A Tab's Shell Ends") {
                        director.end(tab.id)
                    }
                }

                if let workspace {
                    Button("Another Zutto Opens a Tab") {
                        director.openTab(in: workspace.id)
                    }
                }

                if let machine {
                    Button("The First Machine Goes") {
                        director.set(.troubled(Trouble(.noAnswer)), of: machine.id)
                    }

                    Button("The First Machine Comes Back") {
                        director.set(.connected, of: machine.id)
                    }

                    Button("Its Zutto Is Updated") {
                        director.set(.updating, of: machine.id)
                    }
                }

                Button("Refuse the Next Change") {
                    director.refuseNextChange(saying: "a catalog has at most 256 sessions")
                }
            }
        }
    }
}
