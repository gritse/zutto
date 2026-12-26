//
//  ZuttoStore+AddAndSave.swift
//  ZuttoEngineLiveTests
//

@testable import ZuttoEngine

extension ZuttoStore {
    /// A machine that is in the list at once, connected or not: tried, and saved all
    /// the same.
    @discardableResult func addAndSave(_ draft: MachineDraft) -> Machine.ID? {
        guard let id = add(draft) else {
            return nil
        }

        save(id)

        return id
    }
}
