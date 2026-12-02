//
//  RelaySession+ShellRelaying.swift
//  Hangar
//

// The session side inside the app is one way of running a shell behind the relay. The
// protocol is the window's view of that side, so it is declared on this side, and the
// session side itself knows nothing of it.

extension RelaySession: ShellRelaying {}
