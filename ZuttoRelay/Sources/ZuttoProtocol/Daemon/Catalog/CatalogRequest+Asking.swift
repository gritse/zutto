//
//  CatalogRequest+Asking.swift
//  Zutto
//

// The words a request is asked with, and a request of each kind. These words keep
// their meaning for good: they are only ever added to.

public nonisolated extension CatalogRequest {
    static let helloWord = "hello"
    static let listWord = "list"
    static let subscribeWord = "subscribe"
    static let createWord = "create"
    static let renameWord = "rename"
    static let setWord = "set"
    static let moveWord = "move"
    static let closeWord = "close"
    static let restartWord = "restart"
    static let pingWord = "ping"
    static let endWord = "end"
    static let retireWord = "retire"
    static let settingsWord = "settings"
    static let claudeSessionsWord = "claude_sessions"
    static let splitWord = "split"
    static let pushSubscribeWord = "push_subscribe"
    static let pushUnsubscribeWord = "push_unsubscribe"
    static let pushTestWord = "push_test"
    static let presenceWord = "presence"
    static let clientWord = "client"
    static let pushLogWord = "push_log"

    /// The fields of a workspace's look that `set` puts back to none (`clear`).
    static let iconField = "icon"
    static let colorField = "color"

    /// The `hello` an agent says to the one that holds the catalog, to have it
    /// handed over: version 1 and `min_version` 1, for good, whatever the agents
    /// speak otherwise, so that every agent that knows `retire` answers it.
    static let handoverHello = hello(.handover)

    /// The first line on a connection: which versions of the protocol the asker
    /// speaks.
    static func hello(_ version: CatalogVersion = .current) -> CatalogRequest {
        var request = CatalogRequest(ask: helloWord)

        request.version = version.version
        request.minVersion = version.minVersion

        return request
    }

    /// The whole catalog, once.
    static func list(id: Int) -> CatalogRequest {
        CatalogRequest(ask: listWord, id: id)
    }

    /// Every change from the asker's revision of a catalog on, and then each as it
    /// is made.
    static func subscribe(id: Int, since: Int, catalog: String? = nil) -> CatalogRequest {
        var request = CatalogRequest(ask: subscribeWord, id: id)

        request.since = since
        request.catalogID = catalog

        return request
    }

    static func create(id: Int, _ workspace: CatalogWorkspace, at index: Int? = nil) -> CatalogRequest {
        var request = CatalogRequest(ask: createWord, id: id)

        request.workspace = workspace.id
        request.number = workspace.number
        request.name = workspace.name
        request.icon = workspace.icon
        request.color = workspace.color
        request.folder = workspace.folder
        request.index = index

        return request
    }

    /// Makes a folder in the folder it says, or in none, at a place among the workspaces
    /// and folders there, the end for `nil`.
    static func create(id: Int, folder: CatalogFolder, at index: Int? = nil) -> CatalogRequest {
        var request = CatalogRequest(ask: createWord, id: id)

        request.folder = folder.id
        request.parent = folder.folder
        request.name = folder.name
        request.index = index

        return request
    }

    static func create(
        id: Int,
        session: String,
        in workspace: String,
        name: String? = nil,
        directory: String? = nil,
        claude: CatalogClaude? = nil,
        at index: Int? = nil
    ) -> CatalogRequest {
        var request = named(createWord, id: id, session: session, workspace: workspace)

        request.name = name
        request.directory = directory
        request.claude = claude
        request.index = index

        return request
    }

    static func rename(id: Int, workspace: String? = nil, session: String? = nil, folder: String? = nil, to name: String?) -> CatalogRequest {
        var request = named(renameWord, id: id, session: session, workspace: workspace)

        request.folder = folder
        request.name = name

        return request
    }

    /// Changes what it carries of a workspace's look, and puts back what `clear`
    /// names.
    static func set(id: Int, workspace: String, icon: String? = nil, color: String? = nil, clear: [String]? = nil) -> CatalogRequest {
        var request = named(setWord, id: id, workspace: workspace)

        request.icon = icon
        request.color = color
        request.clear = clear

        return request
    }

    /// Moves a workspace to a place among the workspaces and folders of its folder, or a
    /// session to a place in a workspace.
    static func move(id: Int, workspace: String, session: String? = nil, to index: Int) -> CatalogRequest {
        var request = named(moveWord, id: id, session: session, workspace: workspace)

        request.index = index

        return request
    }

    /// Moves a workspace into a folder, or with `nil` to the top level, at a place among
    /// the workspaces and folders there.
    static func move(id: Int, workspace: String, into folder: String?, to index: Int) -> CatalogRequest {
        var request = move(id: id, workspace: workspace, to: index)

        request.folder = folder ?? ""

        return request
    }

    /// Moves a folder to a place among the workspaces and folders of the folder it is in.
    static func move(id: Int, folder: String, to index: Int) -> CatalogRequest {
        var request = CatalogRequest(ask: moveWord, id: id)

        request.folder = folder
        request.index = index

        return request
    }

    /// Moves a folder into another, or with `nil` to the top level, at a place among the
    /// workspaces and folders there.
    static func move(id: Int, folder: String, into parent: String?, to index: Int) -> CatalogRequest {
        var request = move(id: id, folder: folder, to: index)

        request.parent = parent ?? ""

        return request
    }

    /// Closes a workspace with its sessions, or one session. With `onlyIfEmpty`, a
    /// workspace only when it has no session.
    static func close(id: Int, workspace: String? = nil, session: String? = nil, onlyIfEmpty: Bool? = nil) -> CatalogRequest {
        var request = named(closeWord, id: id, session: session, workspace: workspace)

        request.onlyIfEmpty = onlyIfEmpty

        return request
    }

    /// Deletes a folder; what is in it stays, where the folder was.
    static func close(id: Int, folder: String) -> CatalogRequest {
        var request = CatalogRequest(ask: closeWord, id: id)

        request.folder = folder

        return request
    }

    /// Has a phone told when a program needs the person, from now on, in place of what it
    /// asked before.
    static func pushSubscribe(id: Int, _ push: CatalogPush) -> CatalogRequest {
        var request = CatalogRequest(ask: pushSubscribeWord, id: id)

        request.push = push

        return request
    }

    /// Has a phone told nothing any more.
    static func pushUnsubscribe(id: Int, phone: String) -> CatalogRequest {
        var request = CatalogRequest(ask: pushUnsubscribeWord, id: id)

        request.push = CatalogPush(phone: phone)

        return request
    }

    /// Has a message sent to a phone at once, for the person to see that one arrives. It is
    /// answered once it went, or did not.
    static func pushTest(id: Int, phone: String) -> CatalogRequest {
        var request = CatalogRequest(ask: pushTestWord, id: id)

        request.push = CatalogPush(phone: phone)

        return request
    }

    /// Says whether somebody is at the Mac of the Zutto that asks, for so many seconds.
    static func presence(id: Int, _ presence: CatalogPresence) -> CatalogRequest {
        var request = CatalogRequest(ask: presenceWord, id: id)

        request.presence = presence

        return request
    }

    /// Tells what the app that asks knows of itself.
    static func client(id: Int, _ client: CatalogClient) -> CatalogRequest {
        var request = CatalogRequest(ask: clientWord, id: id)

        request.client = client

        return request
    }

    /// Asks for the last lines of what the agent decided about messages to phones.
    static func pushLog(id: Int, lines: Int) -> CatalogRequest {
        var request = CatalogRequest(ask: pushLogWord, id: id)

        request.lines = lines

        return request
    }

    /// Gives a session whose holder ended a new one.
    static func restart(id: Int, session: String, resume: Bool? = nil) -> CatalogRequest {
        var request = named(restartWord, id: id, session: session)

        request.resume = resume

        return request
    }

    /// Starts again every running session whose holder runs the program of another
    /// copy than the agent's own (`CatalogFacts.outdated`), one at a time: answered at
    /// once, and told by the events.
    static func restartOutdated(id: Int) -> CatalogRequest {
        var request = CatalogRequest(ask: restartWord, id: id)

        request.outdated = true

        return request
    }

    static func ping(id: Int) -> CatalogRequest {
        CatalogRequest(ask: pingWord, id: id)
    }

    /// Ends the holder of a session, or of every session, and keeps them as ended.
    static func end(id: Int, session: String? = nil, all: Bool? = nil) -> CatalogRequest {
        var request = named(endWord, id: id, session: session)

        request.all = all

        return request
    }

    /// Asks the agent that holds the catalog to hand it over to a newer one.
    static func retire(id: Int, agent: Int, installed: Int? = nil) -> CatalogRequest {
        var request = CatalogRequest(ask: retireWord, id: id)

        request.agent = agent
        request.installed = installed

        return request
    }

    /// Makes a split, or changes it, to be this layout; without one, the split is
    /// gone and its sessions stay as tabs of their own.
    static func split(id: Int, split: String, layout: CatalogSplitNode?) -> CatalogRequest {
        var request = CatalogRequest(ask: splitWord, id: id)

        request.split = split
        request.layout = layout

        return request
    }

    /// Tells the agent the settings of the Zutto on its Mac (`CatalogSettings`).
    static func settings(id: Int, _ settings: CatalogSettings) -> CatalogRequest {
        var request = CatalogRequest(ask: settingsWord, id: id)

        request.settings = settings

        return request
    }

    /// The Claude Code sessions that run on the agent's Mac outside its catalog, for
    /// an import (`CatalogClaudeSession`).
    static func claudeSessions(id: Int) -> CatalogRequest {
        CatalogRequest(ask: claudeSessionsWord, id: id)
    }

    private static func named(_ ask: String, id: Int, session: String? = nil, workspace: String? = nil) -> CatalogRequest {
        var request = CatalogRequest(ask: ask, id: id)

        request.session = session
        request.workspace = workspace

        return request
    }
}
