import Foundation

/// A rolled ball of snow. `mass` is an area in square points, like every other snow quantity,
/// so a ball's size is exactly the snow that was gathered into it.
public struct Snowball: Sendable {
    enum Support: Equatable, Sendable {
        case none
        case floor
        case body(UInt64)
        case ball(UInt32)
    }

    public let id: UInt32
    public var position: SIMD2<Float>
    public var velocity: SIMD2<Float> = .zero
    public var mass: Float
    public internal(set) var isHeld = false
    var support: Support = .none
    /// Position relative to the supporting window origin or the supporting ball's centre.
    var supportOffset: SIMD2<Float> = .zero

    public var radius: Float { max(1.5, sqrt(mass / .pi)) }
    public var isResting: Bool { support != .none }
}

/// One instanced sprite: a snowball or a snowman feature. 16 bytes, matching the Metal layout.
public struct BallInstance: Sendable, Equatable {
    public static let snow: Float = 0
    public static let coal: Float = 1
    public static let carrot: Float = 2

    public var position: SIMD2<Float>
    public var radius: Float
    public var kind: Float
}

struct SnowballState {
    var nextID: UInt32 = 1
    var heldID: UInt32?
    var wasGrabbing = false
    var previousCursor: SIMD2<Float>?
    var cursorVelocity: SIMD2<Float> = .zero
}

/// Snowballs and snowmen: rolled from settled caps, thrown, stacked, and carried by windows.
extension SnowSimulation {
    public static let maximumSnowballs = 18
    public static let maximumBallInstances = 256
    static let maximumSnowballMass: Float = .pi * 46 * 46
    static let minimumSnowballMass: Float = .pi * 3.5 * 3.5

    func clearSnowballs() {
        snowballs.removeAll(keepingCapacity: true)
        ballInstances.removeAll(keepingCapacity: true)
        ballState.heldID = nil
        ballState.wasGrabbing = false
    }

    /// Number of balls beneath this one in its stack.
    func stackDepth(of index: Int) -> Int {
        var depth = 0
        var current = index
        while depth < 4, case .ball(let below) = snowballs[current].support,
              let next = snowballs.firstIndex(where: { $0.id == below }) {
            depth += 1
            current = next
        }
        return depth
    }

    func stepSnowballs(dt: Float, cursor: SIMD2<Float>?) {
        let onScreen = cursor.map { $0.x >= 0 && $0.x <= size.x && $0.y >= 0 && $0.y <= size.y } ?? false
        let grabbing = tool == .snowball && grab && onScreen
        if let cursor, let previous = ballState.previousCursor, dt > 0 {
            let instant = (cursor - previous) / dt
            ballState.cursorVelocity += (instant - ballState.cursorVelocity) * min(1, dt * 18)
        } else { ballState.cursorVelocity = .zero }

        if grabbing, let cursor {
            if !ballState.wasGrabbing { beginGrab(at: cursor) }
            if let held = ballState.heldID, let index = snowballs.firstIndex(where: { $0.id == held }) {
                let from = ballState.previousCursor ?? cursor
                snowballs[index].position = cursor
                snowballs[index].velocity = ballState.cursorVelocity
                gatherSnow(into: index, from: from, to: cursor)
            }
        } else if ballState.wasGrabbing { releaseHeld() }
        ballState.wasGrabbing = grabbing
        ballState.previousCursor = cursor

        guard !snowballs.isEmpty else {
            if !ballInstances.isEmpty { ballInstances.removeAll(keepingCapacity: true) }
            return
        }
        followSupports()
        for index in snowballs.indices where !snowballs[index].isHeld && !snowballs[index].isResting {
            integrate(index, dt: dt)
        }
        rebuildBallInstances()
    }

    private func beginGrab(at cursor: SIMD2<Float>) {
        var nearest: (index: Int, distance: Float)?
        for (index, ball) in snowballs.enumerated() {
            let offset = ball.position - cursor
            let distance = hypot(offset.x, offset.y) - ball.radius
            if distance < 10, nearest == nil || distance < nearest!.distance { nearest = (index, distance) }
        }
        if let nearest {
            snowballs[nearest.index].isHeld = true
            snowballs[nearest.index].support = .none
            ballState.heldID = snowballs[nearest.index].id
        } else if snowballs.count < Self.maximumSnowballs {
            var ball = Snowball(id: ballState.nextID, position: cursor, mass: 0)
            ball.isHeld = true
            ballState.nextID &+= 1
            snowballs.append(ball)
            ballState.heldID = ball.id
        } else { ballState.heldID = nil }
    }

    private func releaseHeld() {
        defer { ballState.heldID = nil }
        guard let held = ballState.heldID, let index = snowballs.firstIndex(where: { $0.id == held }) else { return }
        if snowballs[index].mass < Self.minimumSnowballMass {
            // Too little to hold together: it crumbles back onto whatever is below.
            let ball = snowballs.remove(at: index)
            if ball.mass > 0 { _ = looseSnow.add(mass: ball.mass, at: ball.position) }
            return
        }
        var velocity = ballState.cursorVelocity
        let speed = hypot(velocity.x, velocity.y)
        if speed > 1500 { velocity *= 1500 / speed }
        snowballs[index].isHeld = false
        snowballs[index].velocity = velocity
    }

    /// Rolling picks up the snow the ball travels through, in proportion to distance rolled.
    private func gatherSnow(into index: Int, from start: SIMD2<Float>, to end: SIMD2<Float>) {
        guard snowballs[index].mass < Self.maximumSnowballMass else { return }
        let travel = hypot(end.x - start.x, end.y - start.y)
        guard travel > 0.05 else { return }
        let reach = max(14, snowballs[index].radius + 5)
        let rate = min(1, travel / (reach * 0.6))
        for drift in drifts {
            let surface = drift.surface
            guard end.x + reach >= surface.x, end.x - reach <= surface.x + surface.width,
                  end.y + reach >= surface.y - drift.depthLimit - 14, end.y - reach <= surface.y + surface.drop + 2 else { continue }
            let first = max(0, Int((end.x - reach - surface.x) / drift.spacing))
            let last = min(drift.heights.count - 1, Int(ceil((end.x + reach - surface.x) / drift.spacing)))
            guard first <= last else { continue }
            for i in first...last where drift.heights[i] > 0.001 {
                let localX = Float(i) * drift.spacing
                guard surface.isExposed(at: localX) else { continue }
                let dx = surface.x + localX - end.x
                guard abs(dx) < reach else { continue }
                let half = sqrt(max(0, reach * reach - dx * dx))
                let base = surface.baseY(at: localX)
                let top = base - drift.heights[i]
                let overlap = max(0, min(base, end.y + half) - max(top, end.y - half))
                guard overlap > 0 else { continue }
                let room = Self.maximumSnowballMass - snowballs[index].mass
                let removed = min(drift.heights[i], overlap * rate, room / drift.spacing)
                guard removed > 0 else { continue }
                drift.heights[i] -= removed
                snowballs[index].mass += removed * drift.spacing
                meshDirty = true
                interactionDirty = true
            }
        }
    }

    /// Top of the snow lying on the desktop floor at this x.
    func floorY(at x: Float) -> Float {
        guard let ground = drifts.first(where: { $0.surface.id == DesktopSceneBuilder.groundID }) else { return size.y }
        return size.y - ground.height(at: x - ground.surface.x)
    }

    /// Resting balls ride their window or the ball beneath them, and fall when it goes away.
    private func followSupports() {
        // A ball on the floor rises with the snow building up around it, and sinks if it is cleared.
        for index in snowballs.indices where snowballs[index].support == .floor {
            snowballs[index].position.y = floorY(at: snowballs[index].position.x) - snowballs[index].radius * 0.8
        }
        for index in snowballs.indices {
            guard case .body(let id) = snowballs[index].support else { continue }
            if let body = bodies.first(where: { $0.id == id }) {
                let origin = SIMD2(Float(body.bounds.minX), Float(body.bounds.minY))
                let position = origin + snowballs[index].supportOffset
                // A resized window can leave the ball past its edge.
                if position.x < Float(body.bounds.minX) - 1 || position.x > Float(body.bounds.maxX) + 1 {
                    snowballs[index].support = .none
                } else { snowballs[index].position = position }
            } else { snowballs[index].support = .none }
        }
        for _ in 0..<3 {
            for index in snowballs.indices {
                guard case .ball(let below) = snowballs[index].support else { continue }
                if let parent = snowballs.first(where: { $0.id == below }), !parent.isHeld, parent.isResting {
                    snowballs[index].position = parent.position + snowballs[index].supportOffset
                } else {
                    snowballs[index].support = .none
                    snowballs[index].velocity = .zero
                }
            }
        }
    }

    private func integrate(_ index: Int, dt: Float) {
        var ball = snowballs[index]
        let radius = ball.radius
        ball.velocity.y += 1500 * dt
        ball.velocity.x += wind.velocity.x * 0.15 * dt
        let distance = hypot(ball.velocity.x, ball.velocity.y) * dt
        let steps = max(1, min(8, Int(ceil(distance / max(1, radius * 0.5)))))
        let h = dt / Float(steps)
        for _ in 0..<steps where ball.support == .none {
            ball.position += ball.velocity * h
            if ball.position.x < radius { ball.position.x = radius; ball.velocity.x = abs(ball.velocity.x) * 0.4 }
            if ball.position.x > size.x - radius {
                ball.position.x = size.x - radius
                ball.velocity.x = -abs(ball.velocity.x) * 0.4
            }
            let floor = floorY(at: ball.position.x) + radius * 0.2
            if ball.position.y > floor - radius {
                ball.position.y = floor - radius
                bounce(&ball, normal: SIMD2(0, -1))
                if hypot(ball.velocity.x, ball.velocity.y) < 45 {
                    ball.velocity = .zero
                    ball.support = .floor
                }
            }
            for body in bodies where ball.support == .none {
                let minX = Float(body.bounds.minX), maxX = Float(body.bounds.maxX)
                let minY = Float(body.bounds.minY), maxY = Float(body.bounds.maxY)
                guard ball.position.x + radius > minX, ball.position.x - radius < maxX,
                      ball.position.y + radius > minY, ball.position.y - radius < maxY else { continue }
                let closest = SIMD2(max(minX, min(maxX, ball.position.x)), max(minY, min(maxY, ball.position.y)))
                var normal = ball.position - closest
                var gap = hypot(normal.x, normal.y)
                if gap < 0.001 {
                    // Centre inside the window: leave through the nearest face.
                    let exits: [(Float, SIMD2<Float>)] = [
                        (ball.position.y - minY, SIMD2(0, -1)), (maxY - ball.position.y, SIMD2(0, 1)),
                        (ball.position.x - minX, SIMD2(-1, 0)), (maxX - ball.position.x, SIMD2(1, 0))
                    ]
                    let exit = exits.min { $0.0 < $1.0 }!
                    normal = exit.1
                    ball.position += normal * (exit.0 + radius)
                    gap = radius
                } else {
                    guard gap < radius else { continue }
                    normal /= gap
                    ball.position = closest + normal * radius
                }
                bounce(&ball, normal: normal)
                if normal.y < -0.7, hypot(ball.velocity.x, ball.velocity.y) < 45 {
                    ball.velocity = .zero
                    ball.support = .body(body.id)
                    ball.supportOffset = ball.position - SIMD2(minX, minY)
                }
            }
            for other in snowballs.indices where other != index && ball.support == .none {
                let target = snowballs[other]
                guard !target.isHeld else { continue }
                var normal = ball.position - target.position
                let gap = hypot(normal.x, normal.y)
                let reach = radius + target.radius
                guard gap < reach, gap > 0.001 else { continue }
                normal /= gap
                if target.isResting {
                    ball.position = target.position + normal * reach
                    let speed = hypot(ball.velocity.x, ball.velocity.y)
                    if normal.y < -0.62, speed < 520, radius <= target.radius * 1.15, stackDepth(of: other) < 2 {
                        // Settle onto the ball below, drawn a little toward its centre and pressed in.
                        let x = (ball.position.x - target.position.x) * 0.35
                        let contact = reach * 0.9
                        ball.supportOffset = SIMD2(x, -sqrt(max(0, contact * contact - x * x)))
                        ball.position = target.position + ball.supportOffset
                        ball.velocity = .zero
                        ball.support = .ball(target.id)
                    } else { bounce(&ball, normal: normal) }
                } else {
                    let push = (reach - gap) * 0.5
                    ball.position += normal * push
                    snowballs[other].position -= normal * push
                    bounce(&ball, normal: normal)
                }
            }
        }
        snowballs[index] = ball
    }

    private func bounce(_ ball: inout Snowball, normal: SIMD2<Float>) {
        let along = ball.velocity.x * normal.x + ball.velocity.y * normal.y
        guard along < 0 else { return }
        // Packed snow barely bounces and loses most of its slide on contact.
        let tangent = ball.velocity - normal * along
        ball.velocity = tangent * 0.82 - normal * along * 0.22
    }

    private func rebuildBallInstances() {
        ballInstances.removeAll(keepingCapacity: true)
        for ball in snowballs where ball.mass >= Self.minimumSnowballMass * 0.25 {
            ballInstances.append(BallInstance(position: ball.position, radius: ball.radius, kind: BallInstance.snow))
        }
        // Three stacked balls are a snowman: the top one gets a face, the middle one buttons.
        for index in snowballs.indices where stackDepth(of: index) == 2 {
            guard ballInstances.count + 12 <= Self.maximumBallInstances else { break }
            let head = snowballs[index]
            let r = head.radius, p = head.position
            func add(_ x: Float, _ y: Float, _ size: Float, _ kind: Float) {
                ballInstances.append(BallInstance(position: p + SIMD2(x, y) * r, radius: max(0.9, size * r), kind: kind))
            }
            add(-0.34, -0.24, 0.1, BallInstance.coal)
            add(0.34, -0.24, 0.1, BallInstance.coal)
            for step in -2...2 {
                let t = Float(step)
                add(t * 0.17, 0.5 - abs(t) * abs(t) * 0.045, 0.055, BallInstance.coal)
            }
            add(0.26, 0.08, 0.3, BallInstance.carrot)
            if case .ball(let below) = head.support, let middle = snowballs.first(where: { $0.id == below }) {
                for offset: Float in [-0.42, 0, 0.42] {
                    ballInstances.append(BallInstance(position: middle.position + SIMD2(0, offset * middle.radius),
                                                      radius: max(1, middle.radius * 0.085), kind: BallInstance.coal))
                }
            }
        }
    }
}
