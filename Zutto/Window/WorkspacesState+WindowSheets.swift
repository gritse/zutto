//
//  WorkspacesState+WindowSheets.swift
//  Zutto
//

nonisolated extension WorkspacesState {
    /// The one sheet or alert the window shows now, or `nil`: the one that is up, as long
    /// as there is something for it, and else the first there is something for. The others
    /// wait. None comes up while the question before closing is, which is there already.
    var sheetToShow: WindowSheet? {
        if let up = sheetUp.sheet, hasSomething(for: up) {
            return up
        }

        return closing.confirmation == nil ? WindowSheet.allCases.first(where: hasSomething) : nil
    }

    /// Whether the window has a sheet or an alert up, or the question before closing:
    /// nothing the person asks for that opens another is done meanwhile.
    var isAskingSomething: Bool {
        closing.confirmation != nil || sheetToShow != nil
    }

    /// Notes the sheet that is up, for it to stay up. It runs at the end of every action.
    mutating func followSheets() {
        let sheet = sheetToShow

        // Not written back unchanged, which would copy the state on every action.
        if sheetUp.sheet != sheet {
            sheetUp.sheet = sheet
        }
    }

    /// Whether there is something for a sheet to show, whatever else there is. None of
    /// these may ask what is shown, which is made of them.
    private func hasSomething(for sheet: WindowSheet) -> Bool {
        switch sheet {
        case .directoryPanel: recentDirectories.isChoosing
        case .newFolder: newFolderPrompt != nil
        case .ghosttyImport: ghosttyImport != .idle
        case .claudeSkill: claudeSkill != .idle
        case .claudeImport: claudeImport?.hasSheet == true
        case .machinesQuestion: remotes.question?.isInSettings == false
        case .configFailure: configOpenFailure != nil
        case .machinesFailure: remotes.writeFailure != nil
        case .agentUpdate: agentUpdateNotice != nil && agentUpdateNoticeIsDue
        case .clipboard: clipboardQuestionShown != nil
        }
    }

    /// Why the config was not opened, once its alert may show.
    var configFailureToShow: String? {
        sheetToShow == .configFailure ? configOpenFailure : nil
    }

    /// Why the list of machines was not changed, once its alert may show.
    var machinesFailureToShow: String? {
        sheetToShow == .machinesFailure ? remotes.writeFailure : nil
    }
}
