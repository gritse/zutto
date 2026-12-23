//
//  FakeAppTermination.swift
//  Zutto
//

/// Stands in for the app in previews and tests: it records what it was asked and quits
/// nothing.
final class FakeAppTermination: AppTerminating {
    /// One thing the fake was asked to do.
    enum Call: Equatable {
        case quit
        case answer(Bool)
        case closeOtherWindow
    }

    /// Everything the fake was asked to do, in order.
    private(set) var calls: [Call] = []

    func quit() {
        calls.append(.quit)
    }

    func answer(_ shouldQuit: Bool) {
        calls.append(.answer(shouldQuit))
    }

    func closeOtherWindow() {
        calls.append(.closeOtherWindow)
    }
}
