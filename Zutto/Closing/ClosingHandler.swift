//
//  ClosingHandler.swift
//  Zutto
//

import Foundation

/// Carries out what closing and quitting ask for, and reports the answers as actions:
/// what still runs in the tabs, and what the person said to the question.
final class ClosingHandler {
    /// Receives an answer, as the action that tells the closing.
    var onAction: (ClosingAction) -> Void = { _ in }

    private let questions: any CloseQuestionAsking
    private let app: any AppTerminating
    private let runningProcess: (WorkspaceTab.ID) -> String?

    /// - Parameters:
    ///   - questions: What asks the person before something that is still running is closed.
    ///   - app: What quits the app, and takes the answer when the app asks whether it may.
    ///   - runningProcess: The name of a process a tab's shell is running, or `nil`
    ///     when the shell is idle.
    init(
        questions: any CloseQuestionAsking,
        app: any AppTerminating,
        runningProcess: @escaping (WorkspaceTab.ID) -> String?
    ) {
        self.questions = questions
        self.app = app
        self.runningProcess = runningProcess

        questions.onAnswer = { [weak self] answer in
            switch answer {
            case .keep: self?.onAction(.cancelled)
            case .close: self?.onAction(.confirmed)
            case .closeWithLeftovers: self?.onAction(.confirmedWithLeftovers)
            }
        }
    }

    func execute(_ effect: ClosingEffect) {
        switch effect {
        case .checkRunningProcesses(let target, let tabs, let unseen, let known):
            // What an agent says runs comes first; then a tab's own session; a
            // catalog's tab that is neither is taken to run a program.
            let processNames = tabs.compactMap { tab -> String? in
                if let program = known[tab] {
                    return program
                }

                return unseen.contains(tab) ? nil : runningProcess(tab)
            }
            let unseenNames = unseen.filter { known[$0] == nil }.map { _ in String(localized: "a program in a tab that was not shown yet") }

            onAction(.runningProcessesChecked(target: target, processNames: processNames + unseenNames))

        case .ask(let confirmation):
            questions.ask(confirmation)

        case .withdrawQuestion:
            questions.withdraw()

        case .quit:
            app.quit()

        case .answerQuit(let shouldQuit):
            app.answer(shouldQuit)

        case .closeOtherWindow:
            app.closeOtherWindow()
        }
    }
}
