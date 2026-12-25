//
//  FakeBackgroundTime.swift
//  ZuttoEngine
//

/// Time after the app was left that a test plays: it counts what was asked and given
/// back, and runs out when the test says.
final class FakeBackgroundTime: BackgroundTiming {
    /// How often time was asked for while none was held, and given back while it was.
    private(set) var begun = 0
    private(set) var ended = 0

    private var whenItEnds: (() -> Void)?

    /// Whether time is held now.
    var isHeld: Bool {
        whenItEnds != nil
    }

    func begin(whenItEnds: @escaping () -> Void) {
        guard !isHeld else {
            return
        }

        begun += 1
        self.whenItEnds = whenItEnds
    }

    func end() {
        guard isHeld else {
            return
        }

        ended += 1
        whenItEnds = nil
    }

    /// Plays the system saying that the time runs out.
    func runOut() {
        whenItEnds?()
    }
}
