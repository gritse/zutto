//
//  MachineCounts.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// What a machine's tabs say together, as a row of its page. It reads the machine's
/// counts, so a changed signal draws this row again and not the page, with its
/// sections of rows that are dragged.
struct MachineCounts: View {
    let machine: Machine

    var body: some View {
        CountsLine(counts: machine.counts)
            .accessibilityIdentifier("machine counts")
    }
}
