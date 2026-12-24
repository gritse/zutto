//
//  HostKeyQuestionSection.swift
//  ZuttoEngineDemo
//

import SwiftUI
import UIKit
import ZuttoEngine

/// The key a machine shows and nobody trusted yet, with the command that prints it on
/// the machine, and the button that trusts it.
struct HostKeyQuestionSection: View {
    let question: HostKeyQuestion
    let trust: () -> Void

    var body: some View {
        Section("Host Key to Compare") {
            HostKeyRows(key: question.shown)

            Text("On the machine, this prints its fingerprint:")

            ExactText(text: question.command)
                .accessibilityIdentifier("command")

            Button("Copy the Command") {
                UIPasteboard.general.string = question.command
            }

            Button("Trust This Key", action: trust)
        }
    }
}
