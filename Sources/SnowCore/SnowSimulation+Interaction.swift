import Foundation

/// Glove and shovel interaction with attached profiles and the shared granular field.
extension SnowSimulation {
    func sweep(from start: SIMD2<Float>, to end: SIMD2<Float>, dt: Float) {
        let delta = end - start
        let travel = hypot(delta.x, delta.y)
        let hard = tool == .shovel
        guard hard || travel > 0.01 else { return }
        let radius = tool.radius
        let strength: Float = hard ? 1 : min(0.7, travel / (radius * 1.2))
        for drift in drifts {
            if drift.surface.id == DesktopSceneBuilder.groundID {
                plough(drift, from: start, to: end, radius: radius, hard: hard, strength: strength)
                continue
            }
            guard max(start.x, end.x) + radius >= drift.surface.x,
                  min(start.x, end.x) - radius <= drift.surface.x + drift.surface.width,
                  max(start.y, end.y) + radius >= drift.surface.y - drift.depthLimit - 14,
                  min(start.y, end.y) - radius <= drift.surface.y + drift.surface.drop + 2 else { continue }
            for i in drift.heights.indices where drift.heights[i] > 0.001 {
                let localX = Float(i) * drift.spacing
                guard drift.surface.isExposed(at: localX) else { continue }
                let base = drift.surface.baseY(at: localX)
                let point = SIMD2(drift.surface.x + localX, base - drift.heights[i] * 0.5)
                let nearest = Geometry.closestPoint(to: point, on: start, end)
                let dx = point.x - nearest.x
                guard abs(dx) < radius else { continue }
                let reach = sqrt(max(0, radius * radius - dx * dx))
                let top = base - drift.heights[i]
                let overlap = max(0, min(base, nearest.y + reach) - max(top, nearest.y - reach))
                guard overlap > 0 else { continue }
                // The shovel moves the entire intersected column out of its rigid exclusion area.
                // The glove releases just the volume contacted during this movement.
                let removed = hard ? drift.heights[i] : min(drift.heights[i], overlap * strength)
                let mass = removed * drift.spacing
                let direction = travel > 0.01 ? delta / travel : point - end
                let ingress = SIMD2(point.x, min(point.y, base - looseSnow.cellSize * 0.65))
                let unplaced = looseSnow.add(mass: mass, at: ingress, direction: direction,
                                             excludingCircle: (center: end, radius: radius))
                drift.heights[i] -= (mass - unplaced) / drift.spacing
                if drift.surface.releasesSnowWhenRemoved, unplaced > 0.0001 {
                    // Above another app the desktop material field is solid. Keep pushing
                    // along Spotlight's attached cap instead of deleting or launching snow.
                    let side: Float = abs(delta.x) > 0.01 ? (delta.x > 0 ? 1 : -1)
                        : (point.x < end.x ? -1 : 1)
                    let target = end.x + side * (radius + drift.spacing) - drift.surface.x
                    drift.heights[i] -= unplaced / drift.spacing
                    let remainder = drift.depositMass(at: target, mass: unplaced, direction: side)
                    drift.heights[i] += remainder / drift.spacing
                }
                meshDirty = true
                interactionDirty = true
            }
        }
        looseSnow.brush(from: start, to: end, radius: radius, hard: hard)
    }

    /// Digging in the deep snow on the desktop floor. The tool cuts the drift down to its own
    /// lower edge and banks what it lifts against its leading side, where it lies at the angle
    /// of repose. Nothing is thrown into the air, so a held tool leaves the snow at rest.
    private func plough(_ drift: SnowDrift, from start: SIMD2<Float>, to end: SIMD2<Float>,
                        radius: Float, hard: Bool, strength: Float) {
        let surface = drift.surface, spacing = drift.spacing
        let count = drift.heights.count
        func index(_ x: Float) -> Float { (x - surface.x) / spacing }
        if hard {
            let lower = max(0, Int(index(end.x - radius).rounded(.up)))
            let upper = min(count - 1, Int(index(end.x + radius).rounded(.down)))
            if lower <= upper {
                drift.setCeiling(lower..<(upper + 1)) { i in
                    let dx = surface.x + Float(i) * spacing - end.x
                    let reach = sqrt(max(0, radius * radius - dx * dx))
                    return max(0, surface.baseY(at: Float(i) * spacing) - end.y - reach)
                }
            } else { drift.clearCeiling() }
        }
        let first = max(0, Int(index(min(start.x, end.x) - radius).rounded(.up)))
        let last = min(count - 1, Int(index(max(start.x, end.x) + radius).rounded(.down)))
        guard first <= last else { return }
        let heading = end.x - start.x
        var left: Float = 0, right: Float = 0
        for i in first...last where drift.heights[i] > 0.001 {
            let x = surface.x + Float(i) * spacing
            let base = surface.baseY(at: Float(i) * spacing)
            let height = drift.heights[i]
            let nearest = Geometry.closestPoint(to: SIMD2(x, base - height), on: start, end)
            let dx = x - nearest.x
            guard abs(dx) < radius else { continue }
            let allowed = max(0, base - nearest.y - sqrt(radius * radius - dx * dx))
            guard height > allowed + 0.001 else { continue }
            let removed = (height - allowed) * strength
            drift.heights[i] -= removed
            if abs(heading) > 0.01 ? heading > 0 : x >= end.x { right += removed * spacing }
            else { left += removed * spacing }
        }
        guard left + right > 0.0001 else { return }
        let leftEdge = Int(index(end.x - radius).rounded(.up)) - 1
        let rightEdge = Int(index(end.x + radius).rounded(.down)) + 1
        // At a screen edge there is nowhere further to push, so the snow banks up behind.
        var spill = drift.heap(mass: right, edge: rightEdge, side: 1)
        spill = drift.heap(mass: left + spill, edge: leftEdge, side: -1)
        spill = drift.heap(mass: spill, edge: rightEdge, side: 1)
        if spill > 0.0001 {
            let share = spill / spacing / Float(last - first + 1)
            for i in first...last { drift.heights[i] += share }
        }
        meshDirty = true
        interactionDirty = true
    }
}
