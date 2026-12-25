//
//  Surfaces.swift
//  ZuttoTerminal
//

#if os(iOS)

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
}

#endif
