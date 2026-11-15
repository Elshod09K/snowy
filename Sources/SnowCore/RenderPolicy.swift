import Foundation

public enum Snowfall: String, CaseIterable, Sendable {
    case light = "Light"
    case steady = "Steady"
    case flurry = "Flurry"
    case heavy = "Heavy"

    public var density: Float {
        switch self {
        case .light: 0.55
        case .steady: 1
        case .flurry: 1.65
        case .heavy: 5.5
        }
    }

    /// Share of the flake budget in the air. Only the storm goes past the ordinary budget.
    public var flakeScale: Float {
        self == .heavy ? SimulationBudget.stormFlakeScale : min(1, density / Snowfall.flurry.density)
    }

    /// A storm drives flakes down harder and throws them sideways in long gusts.
    public var isStorm: Bool { self == .heavy }
}

public struct RenderPolicy: Equatable, Sendable {
    public var framesPerSecond: Int
    public var particleScale: Float
    public var renderScale: Float
    public var reducedMotion: Bool
    public var suspended: Bool

    /// A pure policy, so system-state handling can be verified without exercising a GPU.
    public init(lowPower: Bool, thermalLevel: Int, reducedMotion: Bool) {
        self.reducedMotion = reducedMotion
        suspended = thermalLevel >= 3
        framesPerSecond = thermalLevel >= 2 ? 15 : (lowPower ? 20 : 30)
        particleScale = thermalLevel >= 2 ? 0.35 : (lowPower ? 0.55 : 1)
        renderScale = lowPower || thermalLevel >= 2 ? 1 : 1.5
        if reducedMotion {
            framesPerSecond = 15
            particleScale = 0
            renderScale = 1
        }
    }
}

public struct SimulationBudget: Sendable {
    public let flakes: Int
    public let debris: Int
    public let cells: Int
    public let surfaces: Int
    /// Reuse the previous transport allocation as a bounded granular pool, without particle blobs.
    public static let stormFlakeScale: Float = 4
    /// Allocation for falling flakes, including the extra a Heavy storm puts in the air.
    public var flakeCapacity: Int { Int(Float(flakes) * Self.stormFlakeScale) }
    public var maximumGranules: Int { min(cells * 8, debris * 128) }
    public var maximumSnowVertices: Int { (cells + maximumGranules) * 12 }

    public init(flakes: Int = 350, debris: Int = 96, cells: Int = 4096, surfaces: Int = 48) {
        self.flakes = max(0, min(900, flakes))
        self.debris = max(0, min(192, debris))
        self.cells = max(0, min(4096, cells))
        self.surfaces = max(0, min(48, surfaces))
    }
}
