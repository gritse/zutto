//
//  ZuttoStore+Tabs.swift
//  Zutto
//

import ZuttoEngine

extension ZuttoStore {
    /// Makes a tab in the workspace of another one, whose shell starts in the folder that
    /// one is in, as on the Mac.
    func newTab(beside tab: WorkspaceTab) -> WorkspaceTab.ID? {
        newTab(in: tab.workspace, startingIn: tab.directory)
    }

    /// Closes what a question is about when nobody has to be asked, and otherwise hands the
    /// question back: a program runs there, or nobody knows.
    func closeUnlessAsking(_ question: ClosingQuestion?) -> ClosingQuestion? {
        guard let question, !question.needsAsking else {
            return question
        }

        close(question)

        return nil
    }
}
