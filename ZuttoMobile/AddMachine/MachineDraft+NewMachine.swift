//
//  MachineDraft+NewMachine.swift
//  Zutto
//

import Foundation
import ZuttoEngine

extension MachineDraft {
    /// What the form for a new machine begins with: a Mac, as Zutto itself runs on one.
    static var newMachine: MachineDraft {
        var draft = MachineDraft()
        draft.system = .mac

        return draft
    }

    /// The draft as it is added: a machine nobody named is called what its host is.
    var named: MachineDraft {
        guard name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return self
        }

        var draft = self
        draft.name = host

        return draft
    }

    /// Whether something was typed that would be lost with the form.
    var hasTypedText: Bool {
        !host.isEmpty || !user.isEmpty || !name.isEmpty
    }
}
