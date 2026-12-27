//
//  RefusalFeedback.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// Lets the finger feel that what is typed into a terminal does not count, once for a run of
/// refused keys.
struct RefusalFeedback: ViewModifier {
    let terminal: TabTerminal

    @State private var runs = RefusalRuns()

    func body(content: Content) -> some View {
        content
            .onChange(of: RefusedInputs(of: terminal)) { old, new in
                if new.areMore(than: old) {
                    runs.note()
                }
            }
            .sensoryFeedback(.error, trigger: runs.count)
    }
}
