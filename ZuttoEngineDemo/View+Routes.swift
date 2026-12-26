//
//  View+Routes.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

extension View {
    /// Where the lists lead, for the stack this is the root of.
    func routes() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .machine(let id): MachinePage(id: id)
            case .workspace(let id): WorkspacePage(id: id)
            case .place(let place): PlacePage(place: place)
            case .tab(let id): TabPage(id: id)
            case .terminal(let id): TerminalPage(id: id)
            case .terminalAgain(let id): TerminalPage(id: id, isSecond: true)
            case .phoneKey: PhoneKeyPage()
            case .scenes: ScenesPage()
            }
        }
    }
}
