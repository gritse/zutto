//
//  CompiledNumber.swift
//  Zutto Agent
//

import ZuttoAgentNumber

/// What was compiled into the program: Zutto Agent's build number, which `build.sh`
/// reads from the project and hands the Linux build of `zutto-session`. Zutto Agent
/// itself reads its own from its bundle (`AgentOrder.number(ofBundle:)`).
nonisolated enum CompiledNumber {
    /// The number, or `nil` for a build that was handed none, as Xcode's.
    static var agent: Int? {
        let number = zutto_agent_number()

        return number > 0 ? Int(number) : nil
    }
}
