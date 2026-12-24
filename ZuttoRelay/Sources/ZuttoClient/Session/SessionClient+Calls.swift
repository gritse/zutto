//
//  SessionClient+Calls.swift
//  Zutto
//

import ZuttoProtocol

// What the window asks of its session, each call as the request it becomes. None of
// them waits: the request is sent, or kept for the connection that is still to come.

extension SessionClient {
    public func start(_ start: ShellStart) {
        send(.start(start))
    }

    public func write(_ bytes: ArraySlice<UInt8>) {
        send(.write(Array(bytes)))
    }

    public func resize(to size: TerminalSize) {
        send(.resize(size))
    }

    public func restyle(_ colors: WindowColors, ifChanged: Bool = false) {
        send(.restyle(colors, ifChanged: ifChanged))
    }

    public func attach() {
        send(.attach)
    }

    public func detach() {
        send(.detach)
    }

    public func show(_ bytes: [UInt8]) {
        send(.show(bytes))
    }

    public func clearProgramStatus() {
        send(.clearProgramStatus)
    }

    public func giveBack(_ bytes: Int) {
        send(.giveBack(bytes))
    }

    public func terminate() {
        send(.terminate)
    }
}
