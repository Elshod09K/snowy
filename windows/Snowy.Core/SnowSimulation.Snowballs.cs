using System.Numerics;

namespace Snowy.Core;

/// <summary>
/// Snowballs and snowmen: rolled from settled snow, thrown, stacked and carried by windows.
/// A ball's mass is an area in square DIPs, like every other snow quantity, so its size is
/// exactly the snow that was gathered into it.
/// </summary>
public sealed partial class SnowSimulation
{
    public const int MaximumSnowballs = 18;
    private const int MaximumBallSprites = 256;
    private static readonly float MaximumSnowballMass = MathF.PI * 46 * 46;
    private static readonly float MinimumSnowballMass = MathF.PI * 3.5f * 3.5f;

    private readonly List<Snowball> _snowballs = new(MaximumSnowballs);
    private readonly List<BallSprite> _ballSprites = new(MaximumBallSprites);
    private int _nextBallId = 1;
    private int? _heldBallId;
    private bool _heldByKey;
    private bool _wasGrabbing;
    private float _stillTime;
    /// <summary>How long the pointer must rest before a ball rolled without the grab key drops.</summary>
    private const float DropAfterStill = 0.5f;
    /// <summary>Pointer travel per frame, in DIPs, that still counts as resting.</summary>
    private const float StillTravel = 0.6f;
    private Vector2? _previousBallCursor;
    private Vector2 _cursorVelocity;

    /// <summary>
    /// True while the grab key is held. With the Snowball tool it picks up any ball and holds it
    /// until the key is released. Without it, moving through snow rolls a new ball, which follows
    /// the pointer and drops once the pointer rests.
    /// </summary>
    public bool Grab { get; set; }

    /// <summary>Snowballs and snowman faces to draw this frame.</summary>
    public IReadOnlyList<BallSprite> Balls => _ballSprites;

    public int SnowballCount => _snowballs.Count;

    private enum SupportKind { None, Ground, Body, Ball }

    private sealed class Snowball(int id, Vector2 position, float mass)
    {
        public int Id { get; } = id;
        public Vector2 Position = position;
        public Vector2 Velocity;
        public float Mass = mass;
        public bool IsHeld;
        public SupportKind Support;
        /// <summary>Supporting body or ball ID.</summary>
        public long SupportId;
        /// <summary>Position relative to the supporting window's origin or the supporting ball's centre.</summary>
        public Vector2 SupportOffset;
        public float Radius => MathF.Max(1.5f, MathF.Sqrt(Mass / MathF.PI));
        public bool IsResting => Support != SupportKind.None;
    }

    private void ClearSnowballs()
    {
        _snowballs.Clear();
        _ballSprites.Clear();
        _heldBallId = null;
        _heldByKey = false;
        _wasGrabbing = false;
        _stillTime = 0;
    }

    private Snowball? BallById(long id)
    {
        foreach (var ball in _snowballs) if (ball.Id == id) return ball;
        return null;
    }

    /// <summary>Number of balls beneath this one in its stack.</summary>
    private int StackDepth(Snowball ball)
    {
        var depth = 0;
        var current = ball;
        while (depth < 4 && current.Support == SupportKind.Ball && BallById(current.SupportId) is { } below)
        {
            depth++;
            current = below;
        }
        return depth;
    }

    private void StepSnowballs(float dt, Vector2? cursor, SnowTool tool)
    {
        var onScreen = cursor is { } c && c.X >= 0 && c.X <= Width && c.Y >= 0 && c.Y <= Height;
        var inTool = tool == SnowTool.Snowball && onScreen;
        var keyDown = inTool && Grab;
        var travel = cursor is { } now && _previousBallCursor is { } before ? Vector2.Distance(now, before) : 0;
        if (cursor is { } current && _previousBallCursor is { } previous && dt > 0)
        {
            var instant = (current - previous) / dt;
            _cursorVelocity += (instant - _cursorVelocity) * MathF.Min(1, dt * 18);
        }
        else _cursorVelocity = Vector2.Zero;
        _stillTime = travel > StillTravel ? 0 : _stillTime + dt;

        // Let go of the held ball: the tool changed or the pointer left, the grab key came up,
        // or (rolling without the key) the pointer has come to rest.
        if (_heldBallId is not null)
        {
            if (!inTool || _heldByKey && !keyDown || !_heldByKey && !keyDown && _stillTime >= DropAfterStill) ReleaseHeld();
            else if (keyDown) _heldByKey = true;
        }

        if (_heldBallId is null && inTool && cursor is { } point)
        {
            if (keyDown && !_wasGrabbing)
            {
                BeginGrab(point);
                _heldByKey = true;
            }
            else if (!keyDown && travel > StillTravel && IsInSnow(point) && !NearBall(point))
            {
                // Moving through snow starts a new ball. Existing balls are only picked up with the
                // grab key, so passing over a ball or a snowman never knocks it over.
                BeginNewBall(point);
                _heldByKey = false;
            }
        }

        if (_heldBallId is { } held && BallById(held) is { } ball && cursor is { } target)
        {
            var from = _previousBallCursor ?? target;
            ball.Position = target;
            ball.Velocity = _cursorVelocity;
            GatherSnow(ball, from, target);
        }
        _wasGrabbing = keyDown;
        _previousBallCursor = cursor;

        if (_snowballs.Count == 0)
        {
            _ballSprites.Clear();
            return;
        }
        FollowSupports();
        foreach (var each in _snowballs)
            if (!each.IsHeld && !each.IsResting) Integrate(each, dt);
        RebuildBallSprites();
    }

    /// <summary>True when the point is inside settled snow on an exposed surface.</summary>
    private bool IsInSnow(Vector2 point)
    {
        foreach (var surface in _surfaces)
        {
            var local = point.X - (surface.Body?.Left ?? 0);
            if (local < 0 || local > surface.Width || !surface.IsExposedAt(local)) continue;
            var height = surface.HeightAt(local);
            if (height < 1.5f) continue;
            var baseY = surface.BaseY(local);
            if (point.Y >= baseY - height - 3 && point.Y <= baseY + 3) return true;
        }
        return false;
    }

    private bool NearBall(Vector2 point)
    {
        foreach (var ball in _snowballs)
            if (Vector2.Distance(ball.Position, point) < ball.Radius + 10) return true;
        return false;
    }

    private void BeginNewBall(Vector2 cursor)
    {
        if (_snowballs.Count >= MaximumSnowballs) return;
        var ball = new Snowball(_nextBallId++, cursor, 0) { IsHeld = true };
        _snowballs.Add(ball);
        _heldBallId = ball.Id;
    }

    private void BeginGrab(Vector2 cursor)
    {
        Snowball? nearest = null;
        var nearestDistance = float.PositiveInfinity;
        foreach (var ball in _snowballs)
        {
            var distance = Vector2.Distance(ball.Position, cursor) - ball.Radius;
            if (distance < 10 && distance < nearestDistance)
            {
                nearest = ball;
                nearestDistance = distance;
            }
        }
        if (nearest is not null)
        {
            nearest.IsHeld = true;
            nearest.Support = SupportKind.None;
            _heldBallId = nearest.Id;
        }
        else if (_snowballs.Count < MaximumSnowballs)
        {
            var ball = new Snowball(_nextBallId++, cursor, 0) { IsHeld = true };
            _snowballs.Add(ball);
            _heldBallId = ball.Id;
        }
        else _heldBallId = null;
    }

    private void ReleaseHeld()
    {
        var held = _heldBallId;
        _heldBallId = null;
        if (held is null || BallById(held.Value) is not { } ball) return;
        if (ball.Mass < MinimumSnowballMass)
        {
            // Too little to hold together: it crumbles back into loose snow.
            _snowballs.Remove(ball);
            if (ball.Mass > 0)
                _looseSnow.Add(ball.Mass, Vector2.Clamp(ball.Position, new Vector2(_looseSnow.CellSize),
                    new Vector2(Width - _looseSnow.CellSize, Height - _looseSnow.CellSize)), new Vector2(0, 1));
            return;
        }
        var velocity = _heldByKey || _stillTime < DropAfterStill ? _cursorVelocity : Vector2.Zero;
        _heldByKey = false;
        var speed = velocity.Length();
        if (speed > 1500) velocity *= 1500 / speed;
        ball.IsHeld = false;
        ball.Velocity = velocity;
    }

    /// <summary>Rolling picks up the snow the ball travels through, in proportion to distance rolled.</summary>
    private void GatherSnow(Snowball ball, Vector2 start, Vector2 end)
    {
        if (ball.Mass >= MaximumSnowballMass) return;
        var travel = Vector2.Distance(start, end);
        if (travel <= 0.05f) return;
        var reach = MathF.Max(14, ball.Radius + 5);
        var rate = MathF.Min(1, travel / (reach * 0.6f));
        foreach (var surface in _surfaces)
        {
            var originX = surface.Body?.Left ?? 0;
            if (end.X + reach < originX || end.X - reach > originX + surface.Width) continue;
            var first = Math.Max(0, (int)((end.X - reach - originX) / surface.Spacing));
            var last = Math.Min(surface.Heights.Length - 1, (int)MathF.Ceiling((end.X + reach - originX) / surface.Spacing));
            for (var i = first; i <= last; i++)
            {
                if (surface.Heights[i] <= 0.001f || !surface.Exposed[i]) continue;
                var local = i * surface.Spacing;
                var dx = originX + local - end.X;
                if (MathF.Abs(dx) >= reach) continue;
                var half = MathF.Sqrt(MathF.Max(0, reach * reach - dx * dx));
                var baseY = surface.BaseY(local);
                var top = baseY - surface.Heights[i];
                var overlap = MathF.Max(0, MathF.Min(baseY, end.Y + half) - MathF.Max(top, end.Y - half));
                if (overlap <= 0) continue;
                var room = MaximumSnowballMass - ball.Mass;
                var removed = MathF.Min(surface.Heights[i], MathF.Min(overlap * rate, room / surface.Spacing));
                if (removed <= 0) continue;
                surface.Heights[i] -= removed;
                ball.Mass += removed * surface.Spacing;
            }
        }
    }

    /// <summary>Top of the snow lying on the ground at this x.</summary>
    private float GroundY(float x)
    {
        if (Ground is not { } ground) return Height;
        var local = x - (ground.Body?.Left ?? 0);
        if (local < 0 || local > ground.Width) return Height;
        return ground.BaseY(local) - ground.HeightAt(local);
    }

    /// <summary>Resting balls ride their window or the ball beneath them, and fall when it goes away.</summary>
    private void FollowSupports()
    {
        // A ball on the ground rises with the snow building up around it, and sinks if it is cleared.
        foreach (var ball in _snowballs)
            if (ball.Support == SupportKind.Ground)
                ball.Position.Y = GroundY(ball.Position.X) - ball.Radius * 0.8f;
        foreach (var ball in _snowballs)
        {
            if (ball.Support != SupportKind.Body) continue;
            Body? support = null;
            foreach (var body in _bodies) if (body.Id == ball.SupportId) { support = body; break; }
            if (support is { } found)
            {
                var position = new Vector2(found.Left, found.Top) + ball.SupportOffset;
                // A resized window can leave the ball past its edge.
                if (position.X < found.Left - 1 || position.X > found.Right + 1) ball.Support = SupportKind.None;
                else ball.Position = position;
            }
            else ball.Support = SupportKind.None;
        }
        for (var pass = 0; pass < 3; pass++)
        foreach (var ball in _snowballs)
        {
            if (ball.Support != SupportKind.Ball) continue;
            if (BallById(ball.SupportId) is { IsHeld: false, IsResting: true } parent)
                ball.Position = parent.Position + ball.SupportOffset;
            else
            {
                ball.Support = SupportKind.None;
                ball.Velocity = Vector2.Zero;
            }
        }
    }

    private void Integrate(Snowball ball, float dt)
    {
        var radius = ball.Radius;
        ball.Velocity.Y += 1500 * dt;
        ball.Velocity.X += _wind.X * 80 * 0.15f * dt;
        var distance = ball.Velocity.Length() * dt;
        var steps = Math.Clamp((int)MathF.Ceiling(distance / MathF.Max(1, radius * 0.5f)), 1, 8);
        var h = dt / steps;
        for (var step = 0; step < steps && ball.Support == SupportKind.None; step++)
        {
            ball.Position += ball.Velocity * h;
            if (ball.Position.X < radius) { ball.Position.X = radius; ball.Velocity.X = MathF.Abs(ball.Velocity.X) * 0.4f; }
            if (ball.Position.X > Width - radius) { ball.Position.X = Width - radius; ball.Velocity.X = -MathF.Abs(ball.Velocity.X) * 0.4f; }
            if (ball.Position.Y < -400) ball.Velocity.Y = MathF.Max(ball.Velocity.Y, 0);

            var floor = GroundY(ball.Position.X) + radius * 0.2f;
            if (ball.Position.Y > floor - radius)
            {
                ball.Position.Y = floor - radius;
                Bounce(ball, new Vector2(0, -1));
                if (ball.Velocity.Length() < 45)
                {
                    ball.Velocity = Vector2.Zero;
                    ball.Support = SupportKind.Ground;
                }
            }

            foreach (var body in _bodies)
            {
                if (ball.Support != SupportKind.None) break;
                // The ground's own body (the taskbar) is already handled as the ground.
                if (Ground?.Body?.Id == body.Id) continue;
                if (ball.Position.X + radius <= body.Left || ball.Position.X - radius >= body.Right ||
                    ball.Position.Y + radius <= body.Top || ball.Position.Y - radius >= body.Bottom) continue;
                var closest = new Vector2(Math.Clamp(ball.Position.X, body.Left, body.Right), Math.Clamp(ball.Position.Y, body.Top, body.Bottom));
                var normal = ball.Position - closest;
                var gap = normal.Length();
                if (gap < 0.001f)
                {
                    // Centre inside the window: leave through the nearest face.
                    var exits = new (float Distance, Vector2 Normal)[]
                    {
                        (ball.Position.Y - body.Top, new Vector2(0, -1)), (body.Bottom - ball.Position.Y, new Vector2(0, 1)),
                        (ball.Position.X - body.Left, new Vector2(-1, 0)), (body.Right - ball.Position.X, new Vector2(1, 0))
                    };
                    var exit = exits.MinBy(entry => entry.Distance);
                    normal = exit.Normal;
                    ball.Position += normal * (exit.Distance + radius);
                }
                else
                {
                    if (gap >= radius) continue;
                    normal /= gap;
                    ball.Position = closest + normal * radius;
                }
                Bounce(ball, normal);
                if (normal.Y < -0.7f && ball.Velocity.Length() < 45)
                {
                    ball.Velocity = Vector2.Zero;
                    ball.Support = SupportKind.Body;
                    ball.SupportId = body.Id;
                    ball.SupportOffset = ball.Position - new Vector2(body.Left, body.Top);
                }
            }

            foreach (var target in _snowballs)
            {
                if (ball.Support != SupportKind.None) break;
                if (target == ball || target.IsHeld) continue;
                var normal = ball.Position - target.Position;
                var gap = normal.Length();
                var reach = radius + target.Radius;
                if (gap >= reach || gap <= 0.001f) continue;
                normal /= gap;
                if (target.IsResting)
                {
                    ball.Position = target.Position + normal * reach;
                    var speed = ball.Velocity.Length();
                    if (normal.Y < -0.62f && speed < 520 && radius <= target.Radius * 1.15f && StackDepth(target) < 2)
                    {
                        // Settle onto the ball below, drawn a little toward its centre and pressed in.
                        var x = (ball.Position.X - target.Position.X) * 0.35f;
                        var contact = reach * 0.9f;
                        ball.SupportOffset = new Vector2(x, -MathF.Sqrt(MathF.Max(0, contact * contact - x * x)));
                        ball.Position = target.Position + ball.SupportOffset;
                        ball.Velocity = Vector2.Zero;
                        ball.Support = SupportKind.Ball;
                        ball.SupportId = target.Id;
                    }
                    else Bounce(ball, normal);
                }
                else
                {
                    var push = (reach - gap) * 0.5f;
                    ball.Position += normal * push;
                    target.Position -= normal * push;
                    Bounce(ball, normal);
                }
            }
        }
        if (!float.IsFinite(ball.Position.X) || !float.IsFinite(ball.Position.Y))
        {
            ball.Position = new Vector2(Width * 0.5f, 0);
            ball.Velocity = Vector2.Zero;
        }
    }

    private static void Bounce(Snowball ball, Vector2 normal)
    {
        var along = Vector2.Dot(ball.Velocity, normal);
        if (along >= 0) return;
        // Packed snow barely bounces and loses most of its slide on contact.
        var tangent = ball.Velocity - normal * along;
        ball.Velocity = tangent * 0.82f - normal * along * 0.22f;
    }

    private void RebuildBallSprites()
    {
        _ballSprites.Clear();
        foreach (var ball in _snowballs)
            if (ball.Mass >= MinimumSnowballMass * 0.25f)
                _ballSprites.Add(new BallSprite(ball.Position, ball.Radius, BallPart.Snow));
        // Three stacked balls are a snowman: the top one gets a face, the middle one buttons.
        foreach (var head in _snowballs)
        {
            if (StackDepth(head) != 2) continue;
            if (_ballSprites.Count + 12 > MaximumBallSprites) break;
            var r = head.Radius;
            var p = head.Position;
            void Add(float x, float y, float size, BallPart part) =>
                _ballSprites.Add(new BallSprite(p + new Vector2(x, y) * r, MathF.Max(0.9f, size * r), part));
            Add(-0.34f, -0.24f, 0.1f, BallPart.Coal);
            Add(0.34f, -0.24f, 0.1f, BallPart.Coal);
            for (var step = -2; step <= 2; step++)
                Add(step * 0.17f, 0.5f - step * step * 0.045f, 0.055f, BallPart.Coal);
            Add(0.26f, 0.08f, 0.3f, BallPart.Carrot);
            if (BallById(head.SupportId) is { } middle)
                foreach (var offset in new[] { -0.42f, 0f, 0.42f })
                    _ballSprites.Add(new BallSprite(middle.Position + new Vector2(0, offset * middle.Radius),
                        MathF.Max(1, middle.Radius * 0.085f), BallPart.Coal));
        }
    }
}
