//
//  AgentGreeting+Text.swift
//  Zutto
//

import Foundation

nonisolated extension AgentGreeting {
    /// Which agent it is, as the person reads it: the release with the build number, or the
    /// one of them it says. `nil` for an agent that says neither.
    var versionText: String? {
        switch (version, agent) {
        case (let version?, let agent?): "\(version) (\(agent))"
        case (let version?, nil): version
        case (nil, let agent?): String(localized: "build \(String(agent))")
        case (nil, nil): nil
        }
    }
}
