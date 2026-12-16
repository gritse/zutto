//
//  SeenOutputs+ShellRelaying.swift
//  ZuttoTests
//

@testable import Zutto
@testable import ZuttoRelay
@testable import ZuttoRelayTestSupport

extension SeenOutputs {
    /// Reads what the session side of a tab has for the window.
    convenience init(_ session: any ShellRelaying) {
        self.init(session.outputs)
    }
}
