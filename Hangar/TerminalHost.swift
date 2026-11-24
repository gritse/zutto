//
//  TerminalHost.swift
//  Hangar
//

import SwiftTerm
import SwiftUI

/// Hosts the AppKit terminal view in SwiftUI and starts the login shell in it.
struct TerminalHost: NSViewRepresentable {
    let config: Config

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> HangarTerminalView {
        let terminal = HangarTerminalView(frame: .zero)

        terminal.processDelegate = context.coordinator
        terminal.config = config

        let shell = getpwuid(getuid()).map { String(cString: $0.pointee.pw_shell) } ?? "/bin/zsh"

        // A leading dash in argv[0] makes the shell run as a login shell.
        terminal.startProcess(
            executable: shell,
            execName: "-" + (shell as NSString).lastPathComponent,
            currentDirectory: FileManager.default.homeDirectoryForCurrentUser.path
        )

        return terminal
    }

    func updateNSView(_ terminal: HangarTerminalView, context: Context) {
        terminal.config = config
    }

    final class Coordinator: NSObject, LocalProcessTerminalViewDelegate {
        func sizeChanged(source: LocalProcessTerminalView, newCols: Int, newRows: Int) {}

        func setTerminalTitle(source: LocalProcessTerminalView, title: String) {
            source.window?.title = title
        }

        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

        func processTerminated(source: TerminalView, exitCode: Int32?) {
            source.window?.close()
        }
    }
}
