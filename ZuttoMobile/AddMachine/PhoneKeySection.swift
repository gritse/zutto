//
//  PhoneKeySection.swift
//  Zutto
//

import SwiftUI
import ZuttoEngine

/// This iPhone's key, which every machine has to know before it lets the phone in: the
/// line to copy or share, or why there is none.
struct PhoneKeySection: View {
    let key: PhoneKey
    let makeNewKey: () -> Void

    var body: some View {
        Section {
            switch key {
            case .making:
                LabeledContent("Making the key…") {
                    ProgressView()
                }

            case .ready(let line):
                PhoneKeyLine(line: line)
                CopyButton(title: "Copy Key", text: line)

                ShareLink(item: line) {
                    Label("Share Key", systemImage: "square.and.arrow.up")
                }

            case .unusable:
                UnusableKeyRow(makeNewKey: makeNewKey)
            }
        } header: {
            Text("This iPhone's Key")
        } footer: {
            Text("Zutto logs in with this key, not a password. Add it as a line to ~/.ssh/authorized_keys on the machine. All your machines take the same one.")
        }
    }
}

#Preview("Ready") {
    Form {
        PhoneKeySection(key: .ready(line: "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAA Zutto on iPhone")) {}
    }
}

#Preview("Being made") {
    Form {
        PhoneKeySection(key: .making) {}
    }
}

#Preview("Unusable") {
    Form {
        PhoneKeySection(key: .unusable) {}
    }
}
