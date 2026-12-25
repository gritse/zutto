//
//  TabHandler+Attaches.swift
//  ZuttoEngine
//

internal import os
internal import ZuttoClient

// An attach from its beginning to its end, and the view that is the picture.

extension TabHandler {

    func begin(_ asked: TabAttach) {
        let number = asked.number
        let tab = asked.tab

        // A surface in sight brought what makes its views, and the state attaches
        // for no other.
        guard let maker = makers[asked.surface] else {
            EngineLog.tabs.error("An attach was asked for a surface that brought nothing to show it")

            return
        }

        let session = TabSession(attach: number, client: clients.client(for: asked))
        let shell = maker.shell(for: session)

        session.onRefused = { [weak self] in
            self?.terminal(tab)?.refusedInputs += 1
        }

        shell.onPainted = { [weak self] in
            self?.onAction(.painted(attach: number))
        }

        shell.onLost = { [weak self, weak session] in
            guard let self, let session, attaches[number]?.isLetGo == false, let loss = session.loss else {
                return
            }

            let unconfirmed = session.unconfirmed

            session.confirm()
            onAction(.lost(attach: number, loss, unconfirmed: unconfirmed))
        }

        shell.onShellEnded = { [weak self] in
            guard let self, attaches[number]?.isLetGo == false else {
                return
            }

            onAction(.shellEnded(attach: number))
        }

        shell.onGrid = { [weak self] grid in
            guard let self, picture == number, let terminal = terminal(tab), terminal.grid != grid else {
                return
            }

            terminal.grid = grid
        }

        shell.onFocus = { [weak self] hasFocus, changesTheWish in
            guard let self, picture == number, let terminal = terminal(tab) else {
                return
            }

            terminal.took(focus: hasFocus, changingTheWish: changesTheWish)
        }

        // One key used `ctrl` up in one view: it is let go in every view of the tab,
        // or a fresh one would hold it for a key that comes much later.
        shell.onControlUsed = { [weak self] in
            self?.terminal(tab)?.controlWasUsed()
            self?.holdControl(false, in: tab)
        }

        shell.holdsControl = terminal(tab)?.holdsControl == true
        attaches[number] = Attach(tab: tab, session: session, shell: shell)
        shell.attach(for: asked.surface)
    }

    /// Lets go of an attach's connection. Its view stays while it is the picture.
    func letGo(_ number: Int) {
        guard var attach = attaches[number], !attach.isLetGo else {
            return
        }

        let unconfirmed = attach.session.unconfirmed

        attach.isLetGo = true
        attach.session.confirm()
        attach.shell.letGo()
        attaches[number] = attach

        if inputTaker == number {
            inputTaker = nil
        }

        // What was typed and not followed by anything the session printed is taken
        // to have arrived if the machine says that the program of the closed attach
        // ended the ordinary way (`TabClientMaking.endedInOrder`). Otherwise it is in
        // doubt, and told by the tab, whether or not it is still open.
        if let unconfirmed {
            Task { [clients, times, tab = attach.tab] in
                if await !clients.endedInOrder(attach: number, within: times.ending) {
                    onAction(.leftInDoubt(tab, unconfirmed))
                }

                clients.forget(attach: number)
            }
        } else {
            clients.forget(attach: number)
        }

        if picture != number {
            attach.shell.discard()
            attaches[number] = nil
        }
    }

    /// The view an attach painted is the picture from now on, in the surface when
    /// one is in sight, and the picture before it goes.
    func place(_ number: Int, in surface: Int?) {
        guard let attach = attaches[number] else {
            return
        }

        let old = picture

        picture = number

        if let surface {
            put(attach, into: surface)
        }

        if let old, old != number, let before = attaches[old] {
            before.shell.discard()

            if before.isLetGo {
                attaches[old] = nil
            }
        }
    }

    /// Puts an attach's view into a surface, and asserts there what the tab's
    /// terminal holds whichever view it has: `ctrl` for the next key, and the wish
    /// for the keyboard, which was kept until there is something to give it to.
    func put(_ attach: Attach, into surface: Int) {
        attach.shell.place(in: surface)

        guard let terminal = terminal(attach.tab) else {
            return
        }

        if attach.shell.holdsControl != terminal.holdsControl {
            attach.shell.holdsControl = terminal.holdsControl
        }

        if terminal.wantsFocus {
            attach.shell.restoreFocus()
        }
    }

    func dropPicture() {
        guard let number = picture, let attach = attaches[number] else {
            picture = nil

            return
        }

        picture = nil
        attach.shell.discard()

        if attach.isLetGo {
            attaches[number] = nil
        }

        if let terminal = terminal(attach.tab), terminal.grid != nil {
            terminal.grid = nil
        }
    }
}
