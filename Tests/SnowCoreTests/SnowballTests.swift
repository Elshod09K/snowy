import XCTest
@testable import SnowCore

final class SnowballTests: XCTestCase {
    private func simulation() -> SnowSimulation {
        let simulation = SnowSimulation(size: SIMD2(1000, 800), budget: SimulationBudget(flakes: 0), seed: 7)
        simulation.tool = .snowball
        simulation.updateScene(surfaces: [Surface(id: 1, x: 100, y: 400, width: 600)],
                               bodies: [SolidBody(id: 1, bounds: CGRect(x: 100, y: 400, width: 600, height: 200))])
        for i in simulation.drifts[0].heights.indices { simulation.drifts[0].heights[i] = 14 }
        return simulation
    }

    /// Rolls a ball along the cap, optionally carries it somewhere, holds still, then lets go.
    private func roll(_ simulation: SnowSimulation, from start: Float, to end: Float,
                      dropAt drop: SIMD2<Float>? = nil, settle: Bool = true) {
        simulation.grab = true
        let steps = 60
        for step in 0...steps {
            let x = start + (end - start) * Float(step) / Float(steps)
            simulation.step(dt: 1 / 60, cursor: SIMD2(x, 394))
        }
        let rest = drop ?? SIMD2(end, 394)
        for _ in 0..<30 { simulation.step(dt: 1 / 60, cursor: rest) }
        simulation.grab = false
        guard settle else { return }
        for _ in 0..<240 { simulation.step(dt: 1 / 60, cursor: rest) }
    }

    func testRollingMovesCapSnowIntoTheBall() {
        let simulation = simulation()
        let before = simulation.drifts[0].heights.reduce(0, +) * simulation.drifts[0].spacing
        simulation.snowfall = .light
        roll(simulation, from: 200, to: 420, settle: false)
        XCTAssertEqual(simulation.snowballs.count, 1)
        let after = simulation.drifts[0].heights.reduce(0, +) * simulation.drifts[0].spacing
        XCTAssertGreaterThan(simulation.snowballs[0].radius, 8)
        XCTAssertEqual(before - after, simulation.snowballs[0].mass, accuracy: before * 0.02)
    }

    func testReleasedBallRestsOnTheWindowAndRidesIt() {
        let simulation = simulation()
        roll(simulation, from: 200, to: 420)
        let ball = simulation.snowballs[0]
        XCTAssertTrue(ball.isResting)
        XCTAssertEqual(ball.position.y, 400 - ball.radius, accuracy: 0.5)
        simulation.updateScene(surfaces: [Surface(id: 1, x: 160, y: 380, width: 600)],
                               bodies: [SolidBody(id: 1, bounds: CGRect(x: 160, y: 380, width: 600, height: 200))])
        simulation.step(dt: 1 / 60, cursor: nil)
        XCTAssertEqual(simulation.snowballs[0].position.x, ball.position.x + 60, accuracy: 0.5)
        XCTAssertEqual(simulation.snowballs[0].position.y, ball.position.y - 20, accuracy: 0.5)
    }

    func testBallFallsWhenItsWindowCloses() {
        let simulation = simulation()
        roll(simulation, from: 200, to: 420)
        simulation.updateScene(surfaces: [], bodies: [])
        for _ in 0..<240 { simulation.step(dt: 1 / 60, cursor: nil) }
        XCTAssertTrue(simulation.snowballs[0].isResting)
        XCTAssertEqual(simulation.snowballs[0].position.y, 800 - simulation.snowballs[0].radius * 0.8, accuracy: 0.5)
    }

    func testThreeStackedBallsBecomeASnowman() {
        let simulation = simulation()
        roll(simulation, from: 150, to: 400, dropAt: SIMD2(250, 360))
        let base = simulation.snowballs[0].position
        roll(simulation, from: 420, to: 560, dropAt: SIMD2(base.x + 3, base.y - 75))
        XCTAssertEqual(simulation.snowballs.count, 2)
        XCTAssertFalse(simulation.ballInstances.contains { $0.kind == BallInstance.carrot })
        roll(simulation, from: 580, to: 680, dropAt: SIMD2(base.x - 2, base.y - 140))
        XCTAssertEqual(simulation.snowballs.count, 3)
        guard simulation.snowballs.count == 3 else { return }
        XCTAssertTrue(simulation.snowballs.allSatisfy(\.isResting))
        XCTAssertEqual(simulation.ballInstances.filter { $0.kind == BallInstance.carrot }.count, 1)
        XCTAssertLessThan(simulation.snowballs[2].position.y, simulation.snowballs[1].position.y)
        XCTAssertLessThan(simulation.snowballs[1].position.y, simulation.snowballs[0].position.y)
    }

    func testCrumbsAreNotLeftBehindAndClearRemovesBalls() {
        let simulation = simulation()
        simulation.grab = true
        simulation.step(dt: 1 / 60, cursor: SIMD2(500, 100))
        simulation.grab = false
        simulation.step(dt: 1 / 60, cursor: SIMD2(500, 100))
        XCTAssertTrue(simulation.snowballs.isEmpty)
        roll(simulation, from: 200, to: 420)
        simulation.clear()
        XCTAssertTrue(simulation.snowballs.isEmpty)
        XCTAssertTrue(simulation.ballInstances.isEmpty)
    }

    func testHeavyStormPutsMoreFlakesInTheAirWithinItsAllocation() {
        let simulation = SnowSimulation(size: SIMD2(1000, 800), budget: SimulationBudget(flakes: 100), seed: 3)
        simulation.snowfall = .flurry
        simulation.step(dt: 1 / 60, cursor: nil)
        let flurry = simulation.flakes.count
        simulation.snowfall = .heavy
        for _ in 0..<120 { simulation.step(dt: 1 / 60, cursor: nil) }
        XCTAssertGreaterThan(simulation.flakes.count, flurry)
        XCTAssertLessThan(simulation.flakes.count, simulation.budget.flakeCapacity + 1)
        XCTAssertTrue(simulation.flakes.allSatisfy { $0.position.x.isFinite && $0.position.y.isFinite })
    }

    func testSettledSnowIsOneColourFromBaseToCrest() {
        let simulation = SnowSimulation(size: SIMD2(1000, 800), budget: SimulationBudget(flakes: 0), seed: 3)
        simulation.updateSurfaces([Surface(id: 1, x: 100, y: 400, width: 600)])
        for i in simulation.drifts[0].heights.indices { simulation.drifts[0].heights[i] = 16 }
        simulation.rebuildMesh()
        XCTAssertFalse(simulation.mesh.isEmpty)
        XCTAssertTrue(simulation.mesh.allSatisfy { $0.material.x == 1 })
    }

    func testSidewaysWindStillCoversBothScreenEdges() {
        for heading: Float in [90, 135, 270] {
            let simulation = SnowSimulation(size: SIMD2(1000, 800), budget: SimulationBudget(flakes: 300), seed: 5)
            simulation.snowfall = .flurry
            simulation.wind = WindSettings(headingDegrees: heading, speedFraction: 1)
            for _ in 0..<1800 { simulation.step(dt: 1 / 60, cursor: nil) }
            let lower = simulation.flakes.filter { $0.position.y > 400 }
            XCTAssertGreaterThan(lower.filter { $0.position.x < 150 }.count, 5)
            XCTAssertGreaterThan(lower.filter { $0.position.x > 850 }.count, 5)
        }
    }

    private func settledSnow(_ simulation: SnowSimulation) -> Float {
        simulation.drifts.reduce(0) { $0 + $1.heights.reduce(0, +) * $1.spacing }
    }

    func testSnowOnlyBuildsWhereFlakesLandAndBuildsGradually() {
        let empty = SnowSimulation(size: SIMD2(1000, 800), budget: SimulationBudget(flakes: 0), seed: 9)
        let scene = DesktopSceneBuilder.build(
            displayBounds: CGRect(x: 0, y: 0, width: 1000, height: 800), menuInset: 24,
            windows: [DesktopWindowRecord(id: 1, bounds: CGRect(x: 300, y: 300, width: 400, height: 300),
                                          layer: 0, role: .application)])
        empty.updateScene(surfaces: scene.surfaces, bodies: scene.bodies)
        for _ in 0..<600 { empty.step(dt: 1 / 60, cursor: nil) }
        XCTAssertEqual(settledSnow(empty), 0)

        let simulation = SnowSimulation(size: SIMD2(1000, 800), budget: SimulationBudget(flakes: 300), seed: 9)
        simulation.updateScene(surfaces: scene.surfaces, bodies: scene.bodies)
        XCTAssertEqual(settledSnow(simulation), 0)
        for _ in 0..<(60 * 60) { simulation.step(dt: 1 / 60, cursor: nil) }
        let early = settledSnow(simulation)
        for _ in 0..<(60 * 120) { simulation.step(dt: 1 / 60, cursor: nil) }
        let later = settledSnow(simulation)
        XCTAssertGreaterThan(early, 0)
        XCTAssertGreaterThan(later, early * 2)
        let floor = simulation.drifts.first { $0.surface.id == DesktopSceneBuilder.groundID }!
        let cap = simulation.drifts.first { $0.surface.id == 1 }!
        XCTAssertGreaterThan(floor.height(at: 150), 0)
        XCTAssertGreaterThan(cap.height(at: 200), 0)
        // Background flakes pass behind the window and still reach the floor it stands over.
        XCTAssertGreaterThan(floor.height(at: 500), 0)
        let behind = CGRect(x: 300, y: 300, width: 400, height: 300)
        XCTAssertTrue(simulation.flakes.contains {
            $0.isBackground && behind.contains(CGPoint(x: CGFloat($0.position.x), y: CGFloat($0.position.y)))
        })
        XCTAssertFalse(simulation.flakes.contains {
            !$0.isBackground && behind.insetBy(dx: 4, dy: 4).contains(CGPoint(x: CGFloat($0.position.x), y: CGFloat($0.position.y)))
        })
    }

    func testSteepSnowSlidesToTheAngleOfReposeWithoutLosingAny() {
        let simulation = SnowSimulation(size: SIMD2(1000, 800), budget: SimulationBudget(flakes: 0), seed: 9)
        simulation.updateSurfaces([Surface(id: DesktopSceneBuilder.groundID, x: 0, y: 800, width: 1000)])
        let drift = simulation.drifts[0]
        let middle = drift.heights.count / 2
        for i in (middle - 2)...(middle + 2) { drift.heights[i] = 120 }
        let before = settledSnow(simulation)
        for _ in 0..<(60 * 30) { simulation.step(dt: 1 / 60, cursor: nil) }
        XCTAssertEqual(settledSnow(simulation), before, accuracy: before * 0.001)
        var steepest: Float = 0
        for i in 0..<(drift.heights.count - 1) {
            steepest = max(steepest, abs(drift.heights[i] - drift.heights[i + 1]) / drift.spacing)
        }
        XCTAssertLessThan(steepest, SnowDrift.reposeSlope * 1.1)
        XCTAssertGreaterThan(drift.heights[middle], 20)
    }

    func testHeldShovelDigsAStillPitInDeepFloorSnowWithoutLosingAny() {
        let simulation = SnowSimulation(size: SIMD2(1000, 800), budget: SimulationBudget(flakes: 0), seed: 9)
        simulation.tool = .shovel
        simulation.updateSurfaces([Surface(id: DesktopSceneBuilder.groundID, x: 0, y: 800, width: 1000)])
        let drift = simulation.drifts[0]
        for i in drift.heights.indices { drift.heights[i] = 150 }
        let before = settledSnow(simulation)
        let cursor = SIMD2<Float>(500, 700)
        for _ in 0..<300 { simulation.step(dt: 1 / 60, cursor: cursor) }
        // The pit follows the blade, and the lifted snow is banked beside it, not in the air.
        XCTAssertEqual(drift.height(at: 500), 800 - 700 - SnowTool.shovel.radius, accuracy: 1.5)
        XCTAssertGreaterThan(drift.height(at: 500 + SnowTool.shovel.radius + 8), 150)
        XCTAssertEqual(simulation.looseSnow.totalMass, 0, accuracy: 0.01)
        XCTAssertEqual(settledSnow(simulation), before, accuracy: before * 0.001)
        let resting = drift.heights
        simulation.step(dt: 1 / 60, cursor: cursor)
        var moved: Float = 0
        for i in resting.indices { moved += abs(resting[i] - drift.heights[i]) }
        XCTAssertLessThan(moved * drift.spacing, 2)
        // Once the shovel is lifted away the walls slump into the pit.
        for _ in 0..<600 { simulation.step(dt: 1 / 60, cursor: SIMD2(500, 100)) }
        XCTAssertGreaterThan(drift.height(at: 500), 90)
        XCTAssertEqual(settledSnow(simulation), before, accuracy: before * 0.001)
    }
}
