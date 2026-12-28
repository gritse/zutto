//
//  WorkspaceIconNameTests.swift
//  ZuttoMobileTests
//

import Foundation
import Testing
import ZuttoEngine
@testable import ZuttoMobile

struct WorkspaceIconNameTests {
    /// An icon that is added to the list needs one too.
    @Test func everyIconHasANameOfItsOwn() {
        let names = Workspace.icons.compactMap { WorkspaceIconName.name(of: $0) }.map { String(localized: $0) }

        #expect(names.count == Workspace.icons.count)
        #expect(Set(names).count == names.count)
    }
}
