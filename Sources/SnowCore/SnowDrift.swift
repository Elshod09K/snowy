import Foundation

public final class SnowDrift {
    public internal(set) var surface: Surface
    public internal(set) var heights: [Float]
    let spacing: Float
    /// Deepest this support can be buried. The desktop floor has no practical limit.
    let depthLimit: Float
    private var scratch: [Float]
    private var capacities: [Float]
    private var deposition: [Float]
    private var baseCapacities: [Float]
    private var baseDeposition: [Float]
    private var snowfallCapacities: [Float]
    private(set) var cornerWind: [CornerWindEffect]
    /// Highest the snow may stand under a held shovel; infinite everywhere else.
    private var ceiling: [Float]
    private var ceilingRange = 0..<0

    init(surface: Surface, cellCount: Int, windEffects: [CornerWindEffect]? = nil) {
        self.surface = surface
        let count = max(2, cellCount)
        spacing = surface.width / Float(count - 1)
        heights = Array(repeating: 0, count: count)
        scratch = heights
        capacities = heights
        deposition = heights
        baseCapacities = heights
        baseDeposition = heights
        snowfallCapacities = heights
        ceiling = Array(repeating: .infinity, count: count)
        cornerWind = windEffects?.count == count ? windEffects! : Array(repeating: .neutral, count: count)
        let phase = Float(surface.id % 997) * 0.17
        // The shallow Dock ridge should reach its rounded shoulders before tapering.
        let taperWidth: Float = surface.isDock ? min(6, surface.width / 2)
            : (surface.width < 16 ? surface.width / 2 : 13)
        let limit: Float
        let isGround = surface.id == DesktopSceneBuilder.groundID
        if isGround { limit = max(28, surface.y - 30) }
        else if surface.isDock { limit = 13 }
        else if surface.releasesSnowWhenRemoved && !surface.isElevated {
            limit = min(18, max(4, surface.width * 0.32))
        } else { limit = 18 }
        depthLimit = limit
        for i in 0..<count {
            let x = Float(i) * spacing
            let edge = surface.id == DesktopSceneBuilder.groundID ? 1 : min(1, min(x, surface.width - x) / taperWidth)
            let taper = edge * edge * (3 - 2 * edge)
            // A tilted support holds snow up to a level line `limit` above its lowest point.
            let cap = max(0, limit - max(surface.slope * (surface.width - x), -surface.slope * x))
            // Fixed broad lobes: no shimmering noise or random per-frame bumps.
            let lobe = 0.68 + sin(x * 0.027 + phase) * 0.18
                + sin(x * 0.071 + phase * 2) * 0.09
                + sin(x * 0.13 + phase) * 0.05
            capacities[i] = cap * taper
            // The floor keeps filling evenly; only window caps stop at a lobed outline.
            baseCapacities[i] = cap * (isGround ? 1 : lobe) * taper
            snowfallCapacities[i] = baseCapacities[i]
            deposition[i] = (0.18 + lobe * 0.17) * taper
            // A newly found surface starts bare. Snow only arrives as flakes that land on it.
            heights[i] = 0
        }
        baseDeposition = deposition
        applyCornerWind(cornerWind)
    }

    func applyCornerWind(_ effects: [CornerWindEffect]) {
        guard effects.count == heights.count else { return }
        cornerWind = effects
        for i in heights.indices {
            // Wind changes incoming snowfall, never the physical space available to pushed snow.
            snowfallCapacities[i] = effects[i].clear ? 0 : min(capacities[i], baseCapacities[i] * effects[i].capacityScale)
            deposition[i] = baseDeposition[i] * effects[i].depositionScale
        }
    }

    public func height(at localX: Float) -> Float {
        guard localX >= 0, localX <= surface.width, spacing > 0 else { return 0 }
        let coordinate = localX / spacing
        let left = min(heights.count - 2, Int(coordinate))
        let t = coordinate - Float(left)
        return heights[left] + (heights[left + 1] - heights[left]) * t
    }

    func accumulate(dt: Float, intensity: Float) {
        for i in heights.indices where surface.isSnowExposed(at: Float(i) * spacing) {
            if heights[i] < snowfallCapacities[i] {
                heights[i] = min(snowfallCapacities[i], heights[i] + deposition[i] * dt * intensity)
            }
        }
    }

    func deposit(at localX: Float, amount: Float) {
        let center = Int((localX / spacing).rounded())
        for offset in -2...2 {
            let i = center + offset
            guard heights.indices.contains(i), surface.isExposed(at: Float(i) * spacing) else { continue }
            let weight: Float = offset == 0 ? 0.44 : (abs(offset) == 1 ? 0.23 : 0.05)
            heights[i] = min(capacities[i], heights[i] + amount * weight)
        }
    }

    /// Area in square points, independent of profile resolution. Returns mass that could not fit.
    func depositMass(at localX: Float, mass: Float, direction: Float = 0, snowfall: Bool = false) -> Float {
        guard mass.isFinite, mass > 0 else { return 0 }
        guard localX >= 0, localX <= surface.width else { return mass }
        let coordinate = localX / spacing
        let center = max(0, min(heights.count - 1, Int(direction > 0 ? ceil(coordinate)
            : (direction < 0 ? floor(coordinate) : coordinate.rounded()))))
        if snowfall && (!surface.isSnowExposed(at: localX) || cornerWind[center].clear) { return mass }
        var remaining = mass
        for distance in 0...24 {
            for side in 0..<((distance == 0 || direction != 0) ? 1 : 2) {
                let i = center + (direction < 0 ? -distance : (side == 0 ? distance : -distance))
                guard heights.indices.contains(i), surface.isExposed(at: Float(i) * spacing) else { continue }
                if snowfall && (!surface.isSnowExposed(at: Float(i) * spacing) || cornerWind[i].clear) { continue }
                let capacity = snowfall ? snowfallCapacities[i] : capacities[i]
                let accepted = min(remaining, max(0, capacity - heights[i]) * spacing)
                heights[i] += accepted / spacing
                remaining -= accepted
                if remaining <= 0.0001 { return 0 }
            }
        }
        return remaining
    }

    /// One landed flake: its snow is laid over the few points around where it touched down.
    /// Returns what did not fit, which slides off.
    func landFlake(at localX: Float, mass: Float, spread: Float) -> Float {
        guard mass.isFinite, mass > 0, localX >= 0, localX <= surface.width else { return mass }
        let reach = max(1, Int((spread / spacing).rounded(.up)))
        let center = max(0, min(heights.count - 1, Int((localX / spacing).rounded())))
        var total: Float = 0
        for offset in -reach...reach where heights.indices.contains(center + offset) {
            total += Float(reach + 1 - abs(offset))
        }
        guard total > 0 else { return mass }
        var placed: Float = 0
        for offset in -reach...reach {
            let i = center + offset
            guard heights.indices.contains(i), surface.isSnowExposed(at: Float(i) * spacing),
                  !cornerWind[i].clear else { continue }
            let share = mass * Float(reach + 1 - abs(offset)) / total
            let accepted = min(share, max(0, snowfallCapacities[i] - heights[i]) * spacing)
            heights[i] += accepted / spacing
            placed += accepted
        }
        return max(0, mass - placed)
    }

    /// Steepest slope loose snow holds before it slides: tan(38°).
    static let reposeSlope: Float = 0.78
    /// Wind speed, in points per second, at which settled snow starts to drift along a surface.
    static let driftThreshold: Float = 36

    func settle(windX: Float = 0) {
        // Pairwise transfers preserve volume, including when adjacent samples are full.
        for i in heights.indices { scratch[i] = heights[i] }
        let steepest = Self.reposeSlope * spacing
        let blow = max(0, min(1, (abs(windX) - Self.driftThreshold) / 44)) * 0.02
        for i in 0..<(heights.count - 1) {
            guard surface.isExposed(at: Float(i) * spacing),
                  surface.isExposed(at: Float(i + 1) * spacing) else { continue }
            // A tilted support's base drop drives snow toward its lower end.
            let step = heights[i] - heights[i + 1] + surface.slope * spacing
            // Snow holds its shape up to the angle of repose and avalanches beyond it. A slight
            // creep stands in for the fine grains a pile of large drawn flakes cannot show.
            var flux = step * 0.012
            if abs(step) > steepest { flux += (step - (step > 0 ? steepest : -steepest)) * 0.4 }
            // Above the drifting threshold, wind carries surface snow downwind.
            if blow > 0 { flux += (windX > 0 ? heights[i] : -heights[i + 1]) * blow }
            let from = flux > 0 ? i : i + 1
            let to = flux > 0 ? i + 1 : i
            let transfer = min(abs(flux), min(scratch[from], max(0, min(capacities[to], ceiling[to]) - scratch[to])))
            scratch[from] -= transfer
            scratch[to] += transfer
        }
        swap(&heights, &scratch)
    }

    /// A held shovel is solid: snow beside it stands against the blade instead of sliding under.
    func setCeiling(_ range: Range<Int>, _ limit: (Int) -> Float) {
        clearCeiling()
        ceilingRange = range.clamped(to: 0..<heights.count)
        for i in ceilingRange { ceiling[i] = limit(i) }
    }

    func clearCeiling() {
        for i in ceilingRange { ceiling[i] = .infinity }
        ceilingRange = 0..<0
    }

    /// Piles pushed snow against the outside of a tool as a berm lying at the angle of repose,
    /// starting at `edge` and running away from the tool. Returns mass that found no room.
    func heap(mass: Float, edge: Int, side: Int) -> Float {
        guard mass.isFinite, mass > 0.0001 else { return 0 }
        guard heights.indices.contains(edge), side != 0 else { return mass }
        let count = min(256, side > 0 ? heights.count - edge : edge + 1)
        let fall = Self.reposeSlope * spacing
        func filled(_ peak: Float) -> Float {
            var total: Float = 0
            for k in 0..<count { total += max(0, peak - fall * Float(k) - heights[edge + side * k]) }
            return total * spacing
        }
        var low = Float.infinity
        for k in 0..<count { low = min(low, heights[edge + side * k] + fall * Float(k)) }
        var high = heights[edge] + mass / spacing + 1
        for _ in 0..<24 {
            let middle = (low + high) / 2
            if filled(middle) < mass { low = middle } else { high = middle }
        }
        var remaining = mass
        for k in 0..<count {
            let i = edge + side * k
            let accepted = min(remaining, max(0, min(capacities[i], high - fall * Float(k)) - heights[i]) * spacing)
            heights[i] += accepted / spacing
            remaining -= accepted
        }
        return max(0, remaining)
    }

    func copySnow(from previous: SnowDrift) {
        for i in heights.indices {
            heights[i] = min(capacities[i], previous.height(at: Float(i) * spacing))
        }
    }

    func clear() {
        for i in heights.indices { heights[i] = 0 }
    }
}
