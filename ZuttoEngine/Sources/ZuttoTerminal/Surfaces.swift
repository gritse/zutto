//
//  Surfaces.swift
//  ZuttoTerminal
//

#if os(iOS)

internal import ZuttoEngine

/// The surfaces there are, by their numbers. The engine names a surface by its
/// number, each once in a run, and whatever puts a view on screen finds the surface's
/// controller here.
enum Surfaces {
    private struct Held {
        weak var controller: SurfaceController?
    }

    private static var made = 0
    private static var held: [Int: Held] = [:]

    /// Numbers a new surface.
    static func add(_ controller: SurfaceController) -> Int {
        made += 1
        held[made] = Held(controller: controller)
        held = held.filter { $0.value.controller != nil }

        return made
    }

    /// The controller of a surface, while it is there.
    static func controller(of surface: Int) -> SurfaceController? {
        held[surface]?.controller
    }

    /// The controller of the surface in which a terminal is in sight.
    static func controller(showing terminal: TabTerminal) -> SurfaceController? {
        held.values.lazy
            .compactMap(\.controller)
            .first { $0.terminal === terminal && $0.isInSight }
    }
}

#endif
