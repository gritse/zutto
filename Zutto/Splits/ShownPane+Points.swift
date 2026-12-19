//
//  ShownPane+Points.swift
//  Zutto
//

import CoreGraphics

nonisolated extension ShownPane {
    /// Its frame in an area of points, each edge on a whole point: a terminal at a
    /// fraction of a point is drawn blurred on a screen of one pixel a point, and two
    /// panes that share an edge round it alike, so they meet with no gap.
    func frame(in area: CGSize) -> CGRect {
        let minX = (frame.minX * area.width).rounded()
        let maxX = (frame.maxX * area.width).rounded()
        let minY = (frame.minY * area.height).rounded()
        let maxY = (frame.maxY * area.height).rounded()

        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
