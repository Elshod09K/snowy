using System.Numerics;
using Snowy.Core;

var cases = new (string Name, Action Run)[]
{
    ("snowfall collects on the upper surface without passing through windows", SnowfallStopsAtFirstSurface),
    ("a moving window hands overlapping snow to the window beneath it", MovingWindowTransfersOverlap),
    ("a newly opened window removes only the snow it covers", NewWindowRemovesCoveredMass),
    ("wind shadow blocks snowfall but shovel placement remains available", WindShadowDoesNotBlockSweeping),
    ("decorations accept falling snow as physical surfaces", DecorationsCatchSnow),
    ("snow from a closed support falls onto the lower exposed window", ClosedSupportSnowFallsDown),
    ("moving windows push covered snow toward either leading side", MovingWindowPushesBothWays),
    ("loose snow rebounds from a window wall on its entry side", ParcelReboundsFromRightWall),
    ("the snow cap continues falling after a surface reaches its limit", SnowfallContinuesAtCapacity),
    ("large synthetic decoration IDs retain a varied cap silhouette", LargeDecorationIdsKeepLobes),
    ("loose snow remains represented while in flight", PushedSnowKeepsVisibleMass),
    ("oversized rounded body corners remain safe and consistent", OversizedBodyCornersAreClamped),
    ("the ground drift keeps rising past the old floor limit in a storm", GroundDriftHasNoLimit),
    ("a bottom taskbar becomes the ground and windows never erase its drift", TaskbarIsGround),
    ("the shovel digs a pit in the drift and banks the snow beside it", ShovelDigsPit),
    ("a steep drift wall slumps to the angle of repose", DriftSlumps),
    ("a rolled snowball gathers snow, falls and rests on the ground", SnowballRollsAndRests),
    ("three stacked snowballs make a snowman with a face", SnowmanGetsFace),
    ("without the grab key, rolling through snow makes a ball that drops when the pointer rests", RollWithoutKey),
    ("without the grab key, three carried balls stack into a snowman", SnowmanWithoutKey),
    ("moving over a snowman without the grab key never picks it apart", HoverLeavesSnowman),
};

foreach (var test in cases)
{
    test.Run();
    Console.WriteLine($"PASS {test.Name}");
}

static void SnowfallStopsAtFirstSurface()
{
    var snow = new SnowSimulation(600, 500);
    snow.SetBodies(new[]
    {
        new Body(1, Vector2.Zero, new Vector2(600, 150)),
        new Body(2, new Vector2(0, 250), new Vector2(600, 220)),
    });
    Advance(snow, 900);
    var upper = Profile(snow, 1);
    var lower = Profile(snow, 2);
    Check(upper.Heights.Max() > 1, "The exposed top window should collect snow.");
    Check(lower.Heights.Max() < 0.001f, "The covered lower window must stay clear.");
}

static void MovingWindowTransfersOverlap()
{
    var snow = new SnowSimulation(600, 500);
    var upper = new Body(1, new Vector2(0, 200), new Vector2(600, 190));
    var lower = new Body(2, new Vector2(0, 300), new Vector2(600, 190));
    snow.SetBodies(new[] { upper, lower });
    Advance(snow, 900);
    Check(Profile(snow, 1).Heights.Max() > 1, "The upper window needs a pile before moving.");
    snow.SetBodies(new[] { upper with { Position = new Vector2(0, 310) }, lower });
    Check(Profile(snow, 2).Heights.Max() > 0.1f, "Snow crossing the lower window's top should transfer onto it.");
}

static void NewWindowRemovesCoveredMass()
{
    var snow = new SnowSimulation(600, 500);
    var original = new Body(1, new Vector2(0, 250), new Vector2(600, 200));
    snow.SetBodies(new[] { original });
    Advance(snow, 900);
    var before = Profile(snow, 1);
    var coveredBefore = At(before, 140);
    var clearBefore = At(before, 420);
    Check(coveredBefore > 1 && clearBefore > 1, "The source cap should have snow on both sides.");
    snow.SetBodies(new[]
    {
        original,
        new Body(2, new Vector2(80, 220), new Vector2(140, 260)),
    });
    var after = Profile(snow, 1);
    Check(At(after, 140) < 0.001f, "Snow covered by the new window should be removed.");
    Check(MathF.Abs(At(after, 420) - clearBefore) < 0.05f, "Snow outside the new window must remain.");
}

static void WindShadowDoesNotBlockSweeping()
{
    var snow = new SnowSimulation(700, 500);
    snow.SetBodies(new[]
    {
        new Body(1, new Vector2(80, 260), new Vector2(600, 180)),
        new Body(2, new Vector2(320, 220), new Vector2(110, 30), BodyKind.Window, 0),
    });
    Advance(snow, 900);
    var profile = Profile(snow, 1);
    var before = At(profile, 460);
    Check(before > 1, "The downwind sample must initially have a snow pile.");
    var worldX = profile.X + 460;
    snow.Step(0.05f, Snowfall.Flurry, new Vector2(1, 0), null, SnowTool.Glove, false);
    Check(MathF.Abs(At(Profile(snow, 1), 460) - before) < 0.05f,
        "Changing wind must not eject existing snow from its shadow.");
    snow.Step(0.05f, Snowfall.Flurry, new Vector2(1, 0), new Vector2(worldX, profile.Y - before * 0.5f), SnowTool.Shovel, false);
    Check(At(Profile(snow, 1), 460) < before, "The shovel must still remove snow from a wind shadow.");
    Check(snow.TotalLooseMass > 0, "Swept snow must remain in the moving material field.");
    Check(snow.LooseCells.Count > 0 && snow.LooseCells.Count <= 4096 && snow.LooseCellPitch > 0,
        "Loose snow must remain visible in a bounded connected render grid.");
}

static void DecorationsCatchSnow()
{
    var snow = new SnowSimulation(600, 500);
    snow.SetBodies(new[]
    {
        new Body(91, new Vector2(120, 320), new Vector2(360, 80), BodyKind.Decoration, 0),
    });
    Advance(snow, 900);
    Check(Profile(snow, 91).Heights.Max() > 1, "A decoration collider should accumulate snowfall.");
}

static void ClosedSupportSnowFallsDown()
{
    var snow = new SnowSimulation(600, 500);
    var upper = new Body(1, new Vector2(0, 160), new Vector2(600, 120));
    var lower = new Body(2, new Vector2(0, 310), new Vector2(600, 150));
    snow.SetBodies(new[] { upper, lower });
    Advance(snow, 900);
    var carriedMass = Profile(snow, 1).Heights.Sum() * Profile(snow, 1).Spacing;
    Check(carriedMass > 100, "The upper support should have substantial settled snow.");
    snow.SetBodies(new[] { lower });
    Check(snow.TotalLooseMass > carriedMass * 0.99f, "Closing the support should release its snow into gravity.");
    Advance(snow, 160);
    Check(Profile(snow, 2).Heights.Max() > 1, "Released snow should settle on the newly exposed lower window.");
}

static void MovingWindowPushesBothWays()
{
    AssertLeadingPush(700, 100, expectRight: false);
    AssertLeadingPush(-180, 340, expectRight: true);
}

static void AssertLeadingPush(float startingX, float targetX, bool expectRight)
{
    var snow = new SnowSimulation(600, 500);
    var support = new Body(1, new Vector2(0, 300), new Vector2(600, 180));
    snow.SetBodies(new[] { support });
    Advance(snow, 900);
    Check(Profile(snow, 1).Heights.Max() > 1, "The stationary support should hold snow before the window arrives.");

    var oldWindow = new Body(2, new Vector2(startingX, 240), new Vector2(120, 120));
    var movedWindow = oldWindow with { Position = new Vector2(targetX, 240) };
    snow.SetBodies(new[] { support, oldWindow });
    snow.SetBodies(new[] { support, movedWindow });
    Check(snow.TotalLooseMass > 0, "The moving window should dislodge snow it sweeps through.");
    if (expectRight)
        Check(snow.LooseCells.Any(cell => cell.Center.X > targetX + movedWindow.Size.X),
            "Rightward motion should push snow beyond the right boundary.");
    else
        Check(snow.LooseCells.Any(cell => cell.Center.X < targetX),
            "Leftward motion should push snow beyond the left boundary.");
}

static void ParcelReboundsFromRightWall()
{
    var snow = new SnowSimulation(600, 500);
    var support = new Body(1, new Vector2(0, 300), new Vector2(600, 180));
    var wall = new Body(2, new Vector2(240, 260), new Vector2(105, 45), BodyKind.Window, 0);
    snow.SetBodies(new[] { support, wall });
    Advance(snow, 900);

    var oldMover = new Body(3, new Vector2(800, 240), new Vector2(120, 120));
    var newMover = oldMover with { Position = new Vector2(350, 240) };
    snow.SetBodies(new[] { support, wall, oldMover });
    snow.SetBodies(new[] { support, wall, newMover });
    Check(snow.LooseCells.Count > 0 && snow.LooseCells.Min(cell => cell.Center.X) < newMover.Left,
        "The leftward-moving window should eject material toward the nearby wall.");

    Advance(snow, 20);
    Check(snow.LooseCells.Any(cell => cell.Center.X > wall.Right),
        "Material arriving from the wall's right side should rebound to that side.");
}

static void SnowfallContinuesAtCapacity()
{
    var snow = new SnowSimulation(600, 500);
    snow.SetBodies(new[] { new Body(1, new Vector2(0, 300), new Vector2(600, 180)) });
    Advance(snow, 2200);
    Check(Profile(snow, 1).Heights.Max() <= 18.01f, "Snow depth remains capped.");
    var flakeCount = snow.Flakes.Count;
    Advance(snow, 40);
    Check(snow.Flakes.Count == flakeCount && flakeCount > 0, "Snowfall particles continue at the cap.");
}

static void LargeDecorationIdsKeepLobes()
{
    var snow = new SnowSimulation(700, 500);
    snow.SetBodies(new[] { new Body(8_000_000_000_000_123, new Vector2(40, 280), new Vector2(620, 100), BodyKind.Decoration, 0) });
    Advance(snow, 900);
    var heights = Profile(snow, 8_000_000_000_000_123).Heights;
    Check(heights.Max() - heights.Min() > 0.25f,
        "A large decoration ID must not erase the spatial variation in the snow cap.");
}

static void PushedSnowKeepsVisibleMass()
{
    var snow = new SnowSimulation(600, 500);
    var support = new Body(1, new Vector2(0, 300), new Vector2(600, 180));
    snow.SetBodies(new[] { support });
    Advance(snow, 900);
    var before = snow.TotalSettledMass;
    snow.Step(0.05f, Snowfall.Flurry, Vector2.Zero, new Vector2(300, 280), SnowTool.Shovel, false);
    Check(snow.TotalLooseMass > 0 && snow.LooseCells.Count > 0,
        "Swept mass must have a visible cellular representation while it moves.");
    Check(snow.TotalSettledMass < before,
        "Sweeping should take mass off the profile and move it into the field.");
}

static void OversizedBodyCornersAreClamped()
{
    var body = new Body(99, Vector2.Zero, new Vector2(8, 8), BodyKind.Decoration, 100);
    Check(body.Contains(new Vector2(4, 4)), "A tiny body should contain its center after radius clamping.");
    Check(!body.Contains(new Vector2(8, 8)), "The clamped rounded hit box should not include the distant corner.");
}

static void GroundDriftHasNoLimit()
{
    var snow = new SnowSimulation(400, 600);
    snow.SetBodies(Array.Empty<Body>());
    for (var i = 0; i < 20 * 60 * 6; i++) snow.Step(0.05f, Snowfall.Storm, Vector2.Zero, null, SnowTool.Glove, false);
    var floor = snow.Profiles.Single(profile => profile.Id == long.MinValue);
    Check(floor.Heights.Average() > 60, $"Six storm minutes should build the floor well past 28 (got {floor.Heights.Average():0.0}).");
    Check(snow.Flakes.Count > 300, "A storm should fill the air with flakes.");
    Check(floor.Heights.All(float.IsFinite), "The drift must stay finite.");
}

static void TaskbarIsGround()
{
    var snow = new SnowSimulation(600, 500);
    var taskbar = new Body(99, new Vector2(0, 452), new Vector2(600, 48), BodyKind.Taskbar, 0);
    snow.SetBodies(new[] { taskbar });
    for (var i = 0; i < 20 * 60 * 4; i++) snow.Step(0.05f, Snowfall.Storm, Vector2.Zero, null, SnowTool.Glove, false);
    var before = Profile(snow, 99);
    Check(before.Heights.Max() > 30, $"The taskbar should be buried past its old 13 DIP cap (got {before.Heights.Max():0.0}).");
    var mass = before.Heights.Sum();
    snow.SetBodies(new[] { taskbar, new Body(5, new Vector2(100, 300), new Vector2(300, 152)) });
    var after = Profile(snow, 99);
    Check(after.Heights.Sum() >= mass * 0.99f, "Opening a window in front of the drift must not erase it.");
}

static void ShovelDigsPit()
{
    var snow = new SnowSimulation(600, 500);
    snow.SetBodies(Array.Empty<Body>());
    for (var i = 0; i < 20 * 60 * 3; i++) snow.Step(0.05f, Snowfall.Storm, Vector2.Zero, null, SnowTool.Glove, false);
    var floor = snow.Profiles.Single(profile => profile.Id == long.MinValue);
    var depth = At(floor, 300);
    Check(depth > 40, $"Expected a deep drift to dig in (got {depth:0.0}).");
    var massBefore = snow.TotalSettledMass + snow.TotalLooseMass;
    var tool = new Vector2(300, 500 - depth * 0.3f);
    snow.Step(0.05f, Snowfall.Light, Vector2.Zero, tool, SnowTool.Shovel, true);
    snow.Step(0.05f, Snowfall.Light, Vector2.Zero, tool, SnowTool.Shovel, true);
    floor = snow.Profiles.Single(profile => profile.Id == long.MinValue);
    Check(At(floor, 300) < depth * 0.5f, "The shovel should cut a pit under the blade.");
    Check(MathF.Max(At(floor, 250), At(floor, 350)) > depth, "The lifted snow should bank up beside the pit.");
    var massAfter = snow.TotalSettledMass + snow.TotalLooseMass;
    Check(MathF.Abs(massAfter - massBefore) < massBefore * 0.02f, "Digging moves snow; it should not create or destroy it.");
}

static void DriftSlumps()
{
    var snow = new SnowSimulation(400, 600);
    snow.SetBodies(Array.Empty<Body>());
    for (var i = 0; i < 20 * 60 * 3; i++) snow.Step(0.05f, Snowfall.Storm, Vector2.Zero, null, SnowTool.Glove, false);
    // Hold the shovel still: a narrow, deep pit with vertical walls.
    var depth = At(snow.Profiles.Single(profile => profile.Id == long.MinValue), 200);
    for (var i = 0; i < 4; i++) snow.Step(0.05f, Snowfall.Light, Vector2.Zero, new Vector2(200, 600 - 4), SnowTool.Shovel, true);
    for (var i = 0; i < 20 * 30; i++) snow.Step(0.05f, Snowfall.Light, Vector2.Zero, null, SnowTool.Glove, true);
    var floor = snow.Profiles.Single(profile => profile.Id == long.MinValue);
    var steepest = 0f;
    for (var i = 0; i < floor.Heights.Length - 1; i++)
        steepest = MathF.Max(steepest, MathF.Abs(floor.Heights[i] - floor.Heights[i + 1]) / floor.Spacing);
    Check(steepest < 1.0f, $"Walls should slump to near the angle of repose (steepest {steepest:0.00}).");
    Check(depth > 20, "The test needs a real drift.");
}

static void SnowballRollsAndRests()
{
    var snow = new SnowSimulation(600, 500);
    snow.SetBodies(Array.Empty<Body>());
    for (var i = 0; i < 20 * 60 * 2; i++) snow.Step(0.05f, Snowfall.Storm, Vector2.Zero, null, SnowTool.Glove, false);
    var floor = snow.Profiles.Single(profile => profile.Id == long.MinValue);
    var surfaceY = 500 - At(floor, 300);
    snow.Grab = true;
    for (var x = 100; x <= 500; x += 4)
        snow.Step(0.016f, Snowfall.Light, Vector2.Zero, new Vector2(x, surfaceY + 4), SnowTool.Snowball, true);
    Check(snow.SnowballCount == 1, "Holding the grab key should roll one ball.");
    var rolled = snow.Balls.Single(ball => ball.Part == BallPart.Snow);
    Check(rolled.Radius > 8, $"Rolling through the drift should grow the ball (radius {rolled.Radius:0.0}).");
    // Lift it and let go: it drops back and settles on the drift.
    for (var y = (int)surfaceY; y > 100; y -= 20)
        snow.Step(0.016f, Snowfall.Light, Vector2.Zero, new Vector2(500, y), SnowTool.Snowball, true);
    snow.Grab = false;
    for (var i = 0; i < 300; i++) snow.Step(0.016f, Snowfall.Light, Vector2.Zero, new Vector2(10, 10), SnowTool.Snowball, true);
    var ball = snow.Balls.Single(ball => ball.Part == BallPart.Snow);
    floor = snow.Profiles.Single(profile => profile.Id == long.MinValue);
    var ground = 500 - At(floor, ball.Position.X);
    Check(MathF.Abs(ball.Position.Y + ball.Radius - ground) < ball.Radius * 0.5f, $"The ball should rest on the drift (ball bottom {ball.Position.Y + ball.Radius:0}, ground {ground:0}).");
}

static void SnowmanGetsFace()
{
    var snow = new SnowSimulation(600, 500);
    snow.SetBodies(Array.Empty<Body>());
    for (var i = 0; i < 20 * 60 * 3; i++) snow.Step(0.05f, Snowfall.Storm, Vector2.Zero, null, SnowTool.Glove, false);
    // Roll three balls, then lower each one gently onto the stack and let go.
    for (var b = 0; b < 3; b++)
    {
        var stackTop = snow.Balls.Where(ball => ball.Part == BallPart.Snow).Select(ball => ball.Position.Y - ball.Radius).DefaultIfEmpty(500).Min();
        snow.Grab = true;
        var start = 20 + b * 180;
        for (var x = start; x <= start + 160; x += 3)
        {
            var floor = snow.Profiles.Single(profile => profile.Id == long.MinValue);
            snow.Step(0.016f, Snowfall.Light, Vector2.Zero, new Vector2(x, MathF.Min(499, 500 - At(floor, x) + 4)), SnowTool.Snowball, true);
        }
        var held = snow.Balls.Where(ball => ball.Part == BallPart.Snow).OrderBy(ball => ball.Position.Y).Last(ball => MathF.Abs(ball.Position.X - (start + 160)) < 2);
        var cursor = new Vector2(start + 160, held.Position.Y);
        var target = new Vector2(300, stackTop - held.Radius - 4);
        for (var t = 1; t <= 60; t++)
            snow.Step(0.016f, Snowfall.Light, Vector2.Zero, Vector2.Lerp(cursor, target, t / 60f), SnowTool.Snowball, true);
        for (var i = 0; i < 30; i++) snow.Step(0.016f, Snowfall.Light, Vector2.Zero, target, SnowTool.Snowball, true);
        snow.Grab = false;
        for (var i = 0; i < 240; i++) snow.Step(0.016f, Snowfall.Light, Vector2.Zero, target, SnowTool.Snowball, true);
    }
    Check(snow.SnowballCount == 3, $"Expected three balls (got {snow.SnowballCount}).");
    Check(snow.Balls.Any(ball => ball.Part == BallPart.Carrot), "Three stacked balls should get a carrot nose.");
    Check(snow.Balls.Count(ball => ball.Part == BallPart.Coal) >= 10, "The snowman should get coal eyes, a smile and buttons.");
}

static SnowSimulation DeepSnow()
{
    var snow = new SnowSimulation(600, 500);
    snow.SetBodies(Array.Empty<Body>());
    for (var i = 0; i < 20 * 60 * 3; i++) snow.Step(0.05f, Snowfall.Storm, Vector2.Zero, null, SnowTool.Glove, false);
    return snow;
}

static float FloorTop(SnowSimulation snow, float x) =>
    MathF.Min(499, 500 - At(snow.Profiles.Single(profile => profile.Id == long.MinValue), x) + 4);

/// <summary>Roll along the drift, carry the ball to the target, rest there and let it drop. No grab key.</summary>
static void RollCarryDrop(SnowSimulation snow, int startX, int length, Vector2 target)
{
    for (var x = startX; x <= startX + length; x += 3)
        snow.Step(0.016f, Snowfall.Light, Vector2.Zero, new Vector2(x, FloorTop(snow, x)), SnowTool.Snowball, true);
    var from = new Vector2(startX + length, FloorTop(snow, startX + length));
    for (var t = 1; t <= 60; t++)
        snow.Step(0.016f, Snowfall.Light, Vector2.Zero, Vector2.Lerp(from, target, t / 60f), SnowTool.Snowball, true);
    for (var i = 0; i < 240; i++) snow.Step(0.016f, Snowfall.Light, Vector2.Zero, target, SnowTool.Snowball, true);
}

static void RollWithoutKey()
{
    var snow = DeepSnow();
    for (var x = 100; x <= 400; x += 3)
        snow.Step(0.016f, Snowfall.Light, Vector2.Zero, new Vector2(x, FloorTop(snow, x)), SnowTool.Snowball, true);
    Check(snow.SnowballCount == 1, $"Moving through snow should start one ball (got {snow.SnowballCount}).");
    var rolled = snow.Balls.Single(ball => ball.Part == BallPart.Snow);
    Check(MathF.Abs(rolled.Position.X - 400) < 2, "The ball should follow the pointer while it moves.");
    Check(rolled.Radius > 8, $"Rolling should grow the ball (radius {rolled.Radius:0.0}).");
    var rest = new Vector2(400, rolled.Position.Y);
    for (var i = 0; i < 20; i++) snow.Step(0.016f, Snowfall.Light, Vector2.Zero, rest, SnowTool.Snowball, true);
    Check(MathF.Abs(snow.Balls.Single(ball => ball.Part == BallPart.Snow).Position.X - 400) < 2, "A short pause should not drop the ball yet.");
    for (var i = 0; i < 200; i++) snow.Step(0.016f, Snowfall.Light, Vector2.Zero, rest, SnowTool.Snowball, true);
    // Moving away from it again must not pick it back up.
    for (var x = 400; x <= 560; x += 3)
        snow.Step(0.016f, Snowfall.Light, Vector2.Zero, new Vector2(x, 100), SnowTool.Snowball, true);
    var ball = snow.Balls.First(b => b.Part == BallPart.Snow);
    Check(MathF.Abs(ball.Position.X - 400) < 6, $"The dropped ball should stay where it was left (x {ball.Position.X:0}).");
}

static void SnowmanWithoutKey()
{
    var snow = DeepSnow();
    RollCarryDrop(snow, 20, 160, new Vector2(300, FloorTop(snow, 300) - 60));
    for (var b = 1; b < 3; b++)
    {
        var stackTop = snow.Balls.Where(ball => ball.Part == BallPart.Snow).Select(ball => ball.Position.Y - ball.Radius).Min();
        RollCarryDrop(snow, 20 + b * 180, 140, new Vector2(300, stackTop - 50));
    }
    Check(snow.SnowballCount == 3, $"Expected three balls (got {snow.SnowballCount}).");
    Check(snow.Balls.Any(ball => ball.Part == BallPart.Carrot), "Three carried balls should stack into a snowman with a nose.");
}

static void HoverLeavesSnowman()
{
    var snow = DeepSnow();
    RollCarryDrop(snow, 20, 160, new Vector2(300, FloorTop(snow, 300) - 60));
    for (var b = 1; b < 3; b++)
    {
        var stackTop = snow.Balls.Where(ball => ball.Part == BallPart.Snow).Select(ball => ball.Position.Y - ball.Radius).Min();
        RollCarryDrop(snow, 20 + b * 180, 140, new Vector2(300, stackTop - 50));
    }
    var before = snow.Balls.Where(ball => ball.Part == BallPart.Snow).Select(ball => ball.Position).ToArray();
    // Sweep the pointer straight through the snowman and the snow around it.
    for (var y = 120; y <= 499; y += 40)
    for (var x = 220; x <= 380; x += 4)
        snow.Step(0.016f, Snowfall.Light, Vector2.Zero, new Vector2(x, y), SnowTool.Snowball, true);
    var after = snow.Balls.Where(ball => ball.Part == BallPart.Snow).Select(ball => ball.Position).ToArray();
    Check(snow.Balls.Any(ball => ball.Part == BallPart.Carrot), "The snowman should survive the pointer passing over it.");
    for (var i = 0; i < before.Length; i++)
        Check(Vector2.Distance(before[i], after[i]) < 3, "Hovering must not move the snowman's balls.");
}

static void Advance(SnowSimulation simulation, int frames)
{
    for (var i = 0; i < frames; i++) simulation.Step(0.05f, Snowfall.Flurry, Vector2.Zero, null, SnowTool.Glove, false);
}

static SnowProfile Profile(SnowSimulation simulation, long id) => simulation.Profiles.Single(profile => profile.Id == id);

static float At(SnowProfile profile, float x)
{
    var coordinate = x / profile.Spacing;
    var index = Math.Clamp((int)MathF.Floor(coordinate), 0, profile.Heights.Length - 2);
    var fraction = coordinate - index;
    return profile.Heights[index] + (profile.Heights[index + 1] - profile.Heights[index]) * fraction;
}

static void Check(bool condition, string message)
{
    if (!condition) throw new InvalidOperationException(message);
}
