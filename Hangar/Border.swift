//
//  Border.swift
//  Hangar
//

import SwiftUI

/// The band between a rectangle and the same rectangle inset by `x` and `y`.
/// Fill it with the even-odd rule so the inner rectangle stays empty.
struct Border: Shape {
    let x: CGFloat
    let y: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)

        path.addRect(rect.insetBy(dx: x, dy: y))

        return path
    }
}
