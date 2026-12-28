//
//  AddToMessageSheet.swift
//  Zutto
//

import PhotosUI
import SwiftUI

/// The ways to a picture or a file for a message: the newest photos to tap, which the system
/// shows by itself, so that the app is let into no library; the camera; all photos; and files.
struct AddToMessageSheet: View {
    /// How many the message still takes.
    let room: Int

    let add: ([AttachmentSource]) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var chosen: [PhotosPickerItem] = []
    @State private var fromLibrary: [PhotosPickerItem] = []
    @State private var showsCamera = false
    @State private var showsLibrary = false
    @State private var showsFiles = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                newest

                VStack(spacing: 0) {
                    if CameraPicker.isAvailable {
                        AddToMessageRow(title: "Camera", symbol: "camera") { showsCamera = true }
                            .disabled(choice.roomBeside == 0)
                        Divider().padding(.leading, 56)
                    }

                    AddToMessageRow(title: "Photo Library", symbol: "photo.on.rectangle") { showsLibrary = true }
                        .disabled(choice.roomBeside == 0)
                    Divider().padding(.leading, 56)
                    AddToMessageRow(title: "Add Files", symbol: "doc.badge.plus") { showsFiles = true }
                        .disabled(choice.roomBeside == 0)
                }
                .background(.fill.tertiary, in: .rect(cornerRadius: 22, style: .continuous))
                .padding(.horizontal, 16)

                Spacer(minLength: 0)
            }
            .navigationTitle("Add to Message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", systemImage: "checkmark") { finish([]) }
                        .disabled(chosen.isEmpty)
                }
            }
        }
        .presentationDetents([.height(CameraPicker.isAvailable ? 430 : 370)])
        .presentationDragIndicator(.visible)
        .photosPicker(
            isPresented: $showsLibrary,
            selection: $fromLibrary,
            maxSelectionCount: max(choice.roomBeside, 1),
            selectionBehavior: .ordered,
            matching: .images,
            preferredItemEncoding: .compatible,
            photoLibrary: .shared()
        )
        .onChange(of: fromLibrary) {
            if !fromLibrary.isEmpty {
                finish(fromLibrary.map(AttachmentSource.library))
            }
        }
        .fileImporter(isPresented: $showsFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let files) = result, !files.isEmpty {
                finish(files.map(AttachmentSource.file))
            }
        }
        .fullScreenCover(isPresented: $showsCamera) {
            CameraPicker { photo in
                showsCamera = false

                if let photo {
                    finish([.camera(photo)])
                }
            }
            .ignoresSafeArea()
        }
        .holdsFailures()
    }

    private var newest: some View {
        PhotosPicker(
            selection: $chosen,
            maxSelectionCount: room,
            selectionBehavior: .continuousAndOrdered,
            matching: .images,
            preferredItemEncoding: .compatible,
            photoLibrary: .shared()
        ) {
            Text("Photos")
        }
        .photosPickerStyle(.compact)
        .photosPickerDisabledCapabilities([.search, .stagingArea, .collectionNavigation, .selectionActions])
        .photosPickerAccessoryVisibility(.hidden)
        .frame(height: 130)
        .clipShape(.rect(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 16)
    }

    private var choice: AttachmentChoice {
        AttachmentChoice(room: room, ticked: chosen.map(AttachmentSource.library))
    }

    private func finish(_ others: [AttachmentSource]) {
        add(choice.adding(others))
        dismiss()
    }
}

#Preview {
    Text("Message")
        .sheet(isPresented: .constant(true)) {
            AddToMessageSheet(room: 10) { _ in }
        }
}
