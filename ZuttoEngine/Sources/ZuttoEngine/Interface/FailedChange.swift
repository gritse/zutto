//
//  FailedChange.swift
//  ZuttoEngine
//

public import Foundation

/// One thing the person did that was not done: what it was, what it was about, and why not. The list shows what
/// its machine has by then, without it.
public nonisolated struct FailedChange: Hashable, Sendable, Identifiable {
    /// Which failure of this run it is, counted up from 1: two that read the same are two all the same, so a
    /// notice that is put away is never taken for the one that follows it.
    public let id: Int

    public let machine: Machine.ID
    public let what: What

    /// What it was about, as the list called it: the tab or the workspace that was to be renamed, closed or started
    /// again, the workspace a tab was to be made in, the folder a workspace was to be made in, the one thing that
    /// was to be moved. `nil` for several things, for a workspace at the top level, and for what is not in the
    /// list any more.
    public let label: String?

    public let why: Why

    /// A sentence for it, in the app's language, without a host or a user: what was not done, and why.
    public var explanation: LocalizedStringResource {
        let first = String(localized: whatWasNotDone)
        let second = String(localized: reason)

        return .engine("\(first) \(second)")
    }

    public init(id: Int, machine: Machine.ID, what: What, label: String?, why: Why) {
        self.id = id
        self.machine = machine
        self.what = what
        self.label = label
        self.why = why
    }

    /// What the person did. It grows: keep a `default`.
    public enum What: Hashable, Sendable {
        case newTab, newWorkspace, newFolder, rename, look, move, close, delete, startAgain

        /// A new tab was made, alone or with its workspace, and its session did not start: the tab is in the list,
        /// ended, and its label is the change's.
        case start
    }

    /// Why it was not done. It grows: keep a `default`.
    public enum Why: Hashable, Sendable {
        /// Its machine takes no changes now (`takesChanges`): nothing was sent.
        case notConnected

        /// Zutto on the machine refused it, in its words: one line of another machine's text, without control
        /// characters and cut where it gets long, or "status N" where it gave none. Also what the rules of its list
        /// refuse before anything is sent, in the same words.
        case refused(said: String)

        /// The connection went, or the app was left, before the machine answered, and its list, known again, is
        /// without the change. Said only then: a change that was made after all is no failure.
        case noAnswer

        /// What it was about is not in its machine's list any more, or its machine is not listed any more: nothing
        /// was sent, or Zutto on the machine refused it for that.
        case gone

        /// What it was about is there, and the place it was to go to is not any more: the workspace of a new tab,
        /// the folder of a new workspace, the workspace or the folder a thing was to be moved to, or the thing it
        /// was to stand before, which went or only stands in another workspace or folder by now. Nothing was sent,
        /// or Zutto on the machine refused it for that.
        case placeGone

        /// A folder was to go into itself, or into a folder inside it: nothing was sent.
        case intoItself

        /// It names things of more than one machine, as a tab and a place of another machine's list: nothing moves
        /// from one machine to another, and nothing was sent.
        case otherMachine
    }

    private var whatWasNotDone: LocalizedStringResource {
        switch (what, label) {
        case (.newTab, let label?): .engine("No tab was made in “\(label)”.")
        case (.newTab, nil): .engine("No tab was made.")
        case (.newWorkspace, let label?): .engine("No workspace was made in “\(label)”.")
        case (.newWorkspace, nil): .engine("No workspace was made.")
        case (.newFolder, let label?): .engine("The folder “\(label)” was not made.")
        case (.newFolder, nil): .engine("No folder was made.")
        case (.rename, let label?): .engine("“\(label)” was not renamed.")
        case (.rename, nil): .engine("The name was not changed.")
        case (.look, let label?): .engine("The look of “\(label)” was not changed.")
        case (.look, nil): .engine("The look was not changed.")
        case (.move, let label?): .engine("“\(label)” was not moved.")
        case (.move, nil): .engine("The move was not made.")
        case (.close, let label?): .engine("“\(label)” was not closed.")
        case (.close, nil): .engine("Not everything was closed.")
        case (.delete, let label?): .engine("“\(label)” was not ungrouped.")
        case (.delete, nil): .engine("The folder was not ungrouped.")
        case (.startAgain, let label?): .engine("“\(label)” was not started again.")
        case (.startAgain, nil): .engine("The tab was not started again.")
        // A tab without a title is called after its machine: the label would name the machine.
        case (.start, _): .engine("The new tab was made, and its session did not start.")
        }
    }

    private var reason: LocalizedStringResource {
        switch why {
        case .notConnected: .engine("The machine is not connected.")
        case .refused(let said): .engine("Zutto on the machine refused it: “\(said)”.")
        case .noAnswer: .engine("The connection was lost before the machine answered.")
        case .gone where label == nil: .engine("What it was about is not there any more.")
        case .gone: .engine("It is not there any more.")
        case .placeGone: .engine("The place it was to go to is not there any more.")
        case .intoItself: .engine("A folder cannot go into itself or into a folder inside it.")
        case .otherMachine: .engine("It names things of more than one machine.")
        }
    }
}
