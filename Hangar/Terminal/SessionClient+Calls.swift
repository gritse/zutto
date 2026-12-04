//
//  SessionClient+Calls.swift
//  Hangar
//

// What the window asks of its session, each call as the request it becomes. None of
// them waits: the request is sent, or kept for the connection that is still to come.

extension SessionClient {
    func start(executable: String, environment: [String], name: String, directory: String) {
        send(.start(ShellStart(executable: executable, environment: environment, name: name, directory: directory)))
    }

    func write(_ bytes: ArraySlice<UInt8>) {
        send(.write(Array(bytes)))
    }

    func resize(to size: TerminalSize) {
        send(.resize(size))
    }

    func restyle(_ colors: WindowColors, ifChanged: Bool = false) {
        send(.restyle(colors, ifChanged: ifChanged))
    }

    func attach() {
        send(.attach)
    }

    func detach() {
        send(.detach)
    }

    func show(_ bytes: [UInt8]) {
        send(.show(bytes))
    }

    func clearProgramStatus() {
        send(.clearProgramStatus)
    }

    func giveBack(_ bytes: Int) {
        send(.giveBack(bytes))
    }

    func terminate() {
        send(.terminate)
    }
}
