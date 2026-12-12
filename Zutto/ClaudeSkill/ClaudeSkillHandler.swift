//
//  ClaudeSkillHandler.swift
//  Zutto
//

import Foundation
import os

/// Carries out what configuring Zutto through Claude Code asks for, and reports the
/// answers as actions.
final class ClaudeSkillHandler {
    /// Receives an answer, as the action that tells the feature.
    var onAction: (ClaudeSkillAction) -> Void = { _ in }

    private let installer: any ClaudeSkillInstalling
    private let configFile: () throws(ConfigFileError) -> URL
    private let zuttoHome: String?
    private let logger = Logger(subsystem: "com.secfolder.Zutto", category: "ClaudeSkill")

    /// - Parameters:
    ///   - configFile: The config file, with the default config written there first
    ///     when there is none.
    ///   - zuttoHome: The folder `ZUTTO_HOME` names in the app's environment, or `nil`.
    init(installer: any ClaudeSkillInstalling, configFile: @escaping () throws(ConfigFileError) -> URL, zuttoHome: String?) {
        self.installer = installer
        self.configFile = configFile
        self.zuttoHome = zuttoHome
    }

    func execute(_ effect: ClaudeSkillEffect) {
        switch effect {
        case .checkAtLaunch:
            installer.updateIfUnedited()
            onAction(.launchChecked(offerIsDue: !installer.wasOffered && installer.claudeIsFound && !installer.isInstalled))

        case .rememberOffer:
            installer.rememberOffer()

        case .check:
            onAction(.checked(claudeIsFound: installer.claudeIsFound, skillIsInstalled: installer.isInstalled))

        case .install:
            install()

        case .prepareTab:
            prepareTab()
        }
    }

    private func install() {
        do throws(ClaudeSkillError) {
            try installer.install()
            onAction(.installed)
        } catch {
            logger.error("\(error.message, privacy: .public)")
            onAction(.failed(message: error.message))
        }
    }

    private func prepareTab() {
        do throws(ConfigFileError) {
            let folder = try configFile().deletingLastPathComponent().path
            let line = ClaudeSkillLine.make(zuttoHome: zuttoHome, claudeConfigFolder: installer.configFolder)

            onAction(.tabReady(ClaudeSkillTab(folder: folder, line: line)))
        } catch {
            logger.error("\(error.message, privacy: .public)")
            onAction(.failed(message: error.message))
        }
    }
}
