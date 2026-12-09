//
//  ShellStart+Samples.swift
//  ZuttoTests
//

@testable import ZuttoRelay

extension ShellStart {
    static let sample = ShellStart(
        executable: "/bin/zsh",
        environment: ["TERM=xterm-256color", "LANG=en_US.UTF-8"],
        name: "-zsh",
        directory: "/Users/me"
    )
}
