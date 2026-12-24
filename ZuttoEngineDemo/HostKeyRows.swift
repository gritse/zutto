//
//  HostKeyRows.swift
//  ZuttoEngineDemo
//

import SwiftUI
import ZuttoEngine

/// A host key as a person compares it: its kind and its fingerprint.
struct HostKeyRows: View {
    let key: HostKey

    var body: some View {
        LabeledContent("Kind", value: key.kind)

        ExactText(text: key.fingerprint)
            .accessibilityIdentifier("fingerprint")
    }
}
