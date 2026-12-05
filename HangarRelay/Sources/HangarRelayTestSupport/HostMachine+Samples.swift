//
//  HostMachine+Samples.swift
//  HangarTests
//

@testable import HangarRelay

extension HostMachine {
    /// A Linux machine as a command through ssh finds it: the account `claude` with
    /// bash, a short environment, and three shells that can be run. A test of the
    /// session side chooses a shell on this, and never on the machine it runs on.
    static let sample = HostMachine(
        environment: [
            "HOME": "/home/claude",
            "LANG": "C.UTF-8",
            "LOGNAME": "claude",
            "PATH": "/usr/local/bin:/usr/bin:/bin",
            "SHELL": "/bin/bash",
            "SSH_CONNECTION": "192.0.2.4 51234 192.0.2.9 22",
            "USER": "claude",
        ],
        account: HostAccount(name: "claude", home: "/home/claude", shell: "/bin/bash"),
        canRun: { ["/bin/bash", "/usr/bin/fish", "/bin/sh"].contains($0) }
    )
}
