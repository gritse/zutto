//
//  SignalDotCutout.swift
//  Zutto
//

import SwiftUI

/// The area of an icon that stays visible around the dot on its corner, a workspace's
/// or a folder's: all of it but a round hole at the bottom trailing corner. It is meant
/// for an even-odd clip (`SignalDotCorner`).
struct SignalDotCutout: Shape {
    /// The diameter of the hole. Zero leaves the icon whole.
    var diameter: CGFloat

    /// How far the hole reaches beyond the icon's corner.
    var overhang: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)

        guard diameter > 0 else {
            return path
        }

        let hole = CGRect(
            x: rect.maxX + overhang - diameter,
            y: rect.maxY + overhang - diameter,
            width: diameter,
            height: diameter
        )

        path.addEllipse(in: hole)

        return path
    }
}

#Preview {
    Image(systemName: "terminal")
        .font(.largeTitle)
        .clipShape(SignalDotCutout(diameter: 22, overhang: 8), style: FillStyle(eoFill: true))
        .padding()
}
