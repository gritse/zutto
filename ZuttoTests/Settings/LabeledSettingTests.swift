//
//  LabeledSettingTests.swift
//  ZuttoTests
//

import AppKit
import SwiftUI
import Testing
@testable import Zutto

/// How the rows of a pane stand under each other.
@MainActor
struct LabeledSettingTests {
    /// Where each control is in its window.
    private final class Places {
        var middles: [Int: CGFloat] = [:]
    }

    private static func gaps(of labels: [LocalizedStringResource?]) async throws -> [CGFloat] {
        let places = Places()
        let form = Form {
            ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                LabeledSetting(label: label, explanation: nil, warning: nil, isChanged: false, reset: {}) {
                    Toggle("Control", isOn: .constant(true))
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midY } action: {
                            places.middles[index] = $0
                        }
                }
            }
        }
        .formStyle(.columns)

        _ = NSApplication.shared

        let window = NSWindow(
            contentRect: NSRect(x: -10_000, y: -10_000, width: 680, height: 400),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: form)
        window.layoutIfNeeded()

        for _ in 0..<200 where places.middles.count < labels.count {
            try await Task.sleep(for: .milliseconds(10))
        }

        let middles = try labels.indices.map { try #require(places.middles[$0]) }

        return zip(middles, middles.dropFirst()).map { $1 - $0 }
    }

    /// Whichever of them have a label: a group's first row does, the ones under it do not.
    @Test func rowsAreEvenlyApart() async throws {
        let gaps = try await Self.gaps(of: ["At launch:", nil, nil, "Offer:", "Size:", nil])
        let first = try #require(gaps.first)

        #expect(first > 0)
        #expect(gaps.allSatisfy { abs($0 - first) < 0.1 }, "\(gaps)")
    }
}
