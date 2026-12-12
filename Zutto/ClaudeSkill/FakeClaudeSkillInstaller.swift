//
//  FakeClaudeSkillInstaller.swift
//  Zutto
//

/// The skill in memory, for tests and previews: nothing is written.
final class FakeClaudeSkillInstaller: ClaudeSkillInstalling {
    enum Call: Equatable {
        case rememberOffer
        case updateIfUnedited
        case install
    }

    var isInstalled = false
    var claudeIsFound = true
    var skillFolder = "~/.claude/skills/zutto"
    var configFolder: String?
    var wasOffered = false

    /// Why `install` fails, or `nil` for one that writes.
    var failure: ClaudeSkillError?

    private(set) var calls: [Call] = []

    func rememberOffer() {
        calls.append(.rememberOffer)
        wasOffered = true
    }

    func updateIfUnedited() {
        calls.append(.updateIfUnedited)
    }

    func install() throws(ClaudeSkillError) {
        calls.append(.install)

        if let failure {
            throw failure
        }

        isInstalled = true
    }
}
