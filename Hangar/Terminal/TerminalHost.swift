//
//  TerminalHost.swift
//  Hangar
//

import SwiftUI

/// Puts a running terminal on screen. It only hosts the view: the terminal belongs to
/// the window's sessions and outlives this host.
///
/// Give each terminal its own host with `.id`, so a new terminal gets a new host
/// instead of an update to the old one.
struct TerminalHost: NSViewRepresentable {
    let terminal: HangarTerminalView

    func makeNSView(context: Context) -> HangarTerminalView {
        terminal
    }

    func updateNSView(_ terminal: HangarTerminalView, context: Context) {}
}
