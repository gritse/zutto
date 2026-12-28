//
//  NoticeLayout.swift
//  Zutto
//

import SwiftUI

/// Lays a notice out in the room there is: as it is meant to be where it fits, and else with less of it, so that its
/// button is whole in any case.
nonisolated struct NoticeLayout: Layout {
    enum Part: Hashable {
        case title, text, button
    }

    /// From what is best to what fits when nothing else does.
    enum Arrangement: Equatable {
        /// One below the other, with all of the text.
        case whole

        /// The title over one line of the text, where that says enough, and the button beside them.
        case beside

        /// One below the other, with as many lines of the text as there is room for.
        case shortened

        /// The same, closer together.
        case tight

        case titleAndButton
        case button
    }

    /// How high the notice is in each arrangement; `beside` is `nil` where the width does not do.
    struct Heights {
        var whole: CGFloat
        var beside: CGFloat?
        var shortened: CGFloat
        var tight: CGFloat
        var titleAndButton: CGFloat
    }

    static func arrangement(in room: CGFloat, _ heights: Heights) -> Arrangement {
        if heights.whole <= room {
            .whole
        } else if let beside = heights.beside, beside <= room {
            .beside
        } else if heights.shortened <= room {
            .shortened
        } else if heights.tight <= room {
            .tight
        } else if heights.titleAndButton <= room {
            .titleAndButton
        } else {
            .button
        }
    }

    /// Where the parts are put that there is no room for.
    static let outside: CGFloat = -10_000

    /// How high a notice is that is nothing but one of its parts.
    static func height(of part: CGFloat) -> CGFloat {
        part + 2 * close.margin
    }

    /// How wide a notice is at most, and one with its button beside the text.
    private static let width: CGFloat = 360
    private static let widthBeside: CGFloat = 560

    private static let wide = (margin: CGFloat(24), gap: CGFloat(16))
    private static let close = (margin: CGFloat(12), gap: CGFloat(8))

    private struct Plan {
        var size: CGSize
        var places: [Part: CGRect]
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        plan(for: proposal, subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let plan = plan(for: proposal, subviews)

        for subview in subviews {
            if let place = plan.places[subview[PartKey.self]] {
                subview.place(at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY), proposal: ProposedViewSize(place.size))
            } else {
                subview.place(at: CGPoint(x: Self.outside, y: 0), proposal: .zero)
            }
        }
    }

    private func plan(for proposal: ProposedViewSize, _ subviews: Subviews) -> Plan {
        let parts = Dictionary(subviews.map { ($0[PartKey.self], $0) }, uniquingKeysWith: { first, _ in first })
        let width = min(proposal.width ?? Self.width, Self.width)
        let room = proposal.height ?? .infinity
        let beside = beside(in: min(proposal.width ?? Self.width, Self.widthBeside), parts)
        let shown: [Part] = [.title, .text, .button]

        func stacked(_ parts: [Part: LayoutSubview], by spacing: (margin: CGFloat, gap: CGFloat), textHeight: CGFloat?) -> Plan {
            Self.stacked(shown.compactMap { part in parts[part].map { (part, $0) } }, in: width, by: spacing, textHeight: textHeight)
        }

        let whole = stacked(parts, by: Self.wide, textHeight: nil)
        let line = parts[.text]?.sizeThatFits(ProposedViewSize(width: width, height: 0)).height ?? 0
        let shortened = stacked(parts, by: Self.wide, textHeight: line)
        let tight = stacked(parts, by: Self.close, textHeight: line)
        let withoutText = stacked(parts.filter { $0.key != .text }, by: Self.close, textHeight: nil)

        let arrangement = Self.arrangement(in: room, Heights(
            whole: whole.size.height,
            beside: beside?.size.height,
            shortened: shortened.size.height,
            tight: tight.size.height,
            titleAndButton: withoutText.size.height
        ))

        switch arrangement {
        case .whole: return whole
        case .beside: return beside ?? whole
        case .shortened: return stacked(parts, by: Self.wide, textHeight: line + room - shortened.size.height)
        case .tight: return stacked(parts, by: Self.close, textHeight: line + room - tight.size.height)
        case .titleAndButton: return withoutText
        case .button: return parts[.button] == nil ? withoutText : stacked(parts.filter { $0.key == .button }, by: Self.close, textHeight: nil)
        }
    }

    private static func stacked(
        _ parts: [(part: Part, view: LayoutSubview)],
        in width: CGFloat,
        by spacing: (margin: CGFloat, gap: CGFloat),
        textHeight: CGFloat?
    ) -> Plan {
        var places: [Part: CGRect] = [:]
        var y = spacing.margin

        for (index, (part, view)) in parts.enumerated() {
            let inner = width - 2 * spacing.margin
            let size = view.sizeThatFits(ProposedViewSize(width: inner, height: part == .text ? textHeight : nil))

            y += index == 0 ? 0 : spacing.gap
            places[part] = CGRect(x: (width - size.width) / 2, y: y, width: size.width, height: size.height)
            y += size.height
        }

        return Plan(size: CGSize(width: width, height: y + spacing.margin), places: places)
    }

    /// `nil` where the title and the button do not fit beside each other, or one of them is missing.
    private func beside(in most: CGFloat, _ parts: [Part: LayoutSubview]) -> Plan? {
        guard let title = parts[.title], let button = parts[.button] else {
            return nil
        }

        let margin = Self.close.margin + 4
        let titleSize = title.sizeThatFits(.unspecified)
        let buttonSize = button.sizeThatFits(.unspecified)
        let inner = most - 2 * margin - Self.wide.gap - buttonSize.width

        guard titleSize.width <= inner else {
            return nil
        }

        let line = parts[.text]?.sizeThatFits(.unspecified).width ?? 0
        let hasText = Self.saysEnough(inner, of: line)
        let textSize = hasText ? parts[.text]?.sizeThatFits(ProposedViewSize(width: inner, height: 0)) ?? .zero : .zero
        let column = max(titleSize.width, textSize.width)
        let words = titleSize.height + (textSize.height > 0 ? 2 + textSize.height : 0)
        let height = max(words, buttonSize.height)
        let top = margin + (height - words) / 2

        var places: [Part: CGRect] = [
            .title: CGRect(origin: CGPoint(x: margin, y: top), size: titleSize),
            .button: CGRect(origin: CGPoint(x: margin + column + Self.wide.gap, y: margin + (height - buttonSize.height) / 2), size: buttonSize),
        ]

        if hasText {
            places[.text] = CGRect(origin: CGPoint(x: margin, y: top + titleSize.height + 2), size: textSize)
        }

        return Plan(
            size: CGSize(width: 2 * margin + column + Self.wide.gap + buttonSize.width, height: 2 * margin + height),
            places: places
        )
    }

    /// Whether a text that is cut to a width is worth reading: with the largest text two words were left of it.
    static func saysEnough(_ width: CGFloat, of line: CGFloat) -> Bool {
        line > 0 && width >= line / 2
    }

    fileprivate struct PartKey: LayoutValueKey {
        static let defaultValue = Part.title
    }
}

extension View {
    /// Which part of the notice it is, for `NoticeLayout`.
    func noticePart(_ part: NoticeLayout.Part) -> some View {
        layoutValue(key: NoticeLayout.PartKey.self, value: part)
    }
}
