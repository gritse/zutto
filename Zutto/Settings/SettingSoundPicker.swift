//
//  SettingSoundPicker.swift
//  Zutto
//

import SwiftUI
import UniformTypeIdentifiers

/// The menu of the sounds for a reason: none given, Zutto's own, silence, and the
/// system's; and a button for a file.
struct SettingSoundPicker: View {
    /// What VoiceOver calls it: the row's label.
    let label: LocalizedStringResource

    /// Whether it is the sound of all reasons, and not of one that follows it.
    let isForAll: Bool

    /// The system's sounds.
    let names: [String]

    /// The config's word for the sound, or `nil` for none given.
    @Binding var sound: String?

    @State private var isChoosingFile = false

    var body: some View {
        HStack {
            Picker(selection: $sound) {
                if isForAll {
                    Text("Zutto’s own").tag(String?.none)
                } else {
                    Text("Same as all alerts").tag(String?.none)
                    Text("Zutto’s own").tag(String?.some(AttentionSound.ownWord))
                }

                Text("None").tag(String?.some(AttentionSound.silenceWord))

                Divider()

                ForEach(names, id: \.self) { name in
                    Text(name).tag(String?.some(name))
                }

                if let sound, !names.contains(sound), ![AttentionSound.silenceWord, AttentionSound.ownWord].contains(sound) {
                    Divider()

                    Text((sound as NSString).lastPathComponent).tag(String?.some(sound))
                }
            } label: {
                Text(label)
            }
            .labelsHidden()
            .fixedSize()

            Button("Choose File…") {
                isChoosingFile = true
            }
            .accessibilityLabel(Text("Choose File… \(String(localized: label))"))
            .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: [.audio]) { result in
                if case .success(let file) = result {
                    sound = file.path(percentEncoded: false)
                }
            }
        }
    }
}

#Preview {
    SettingSoundPicker(label: "Finished:", isForAll: false, names: ["Glass"], sound: .constant("~/Sounds/bell.wav"))
        .padding()
}
