#include <metal_stdlib>
using namespace metal;

struct FrameUniforms { float2 viewport; float time; float padding; };
struct SnowVertex { float2 position; float2 material; };
struct ParticleInstance { float2 position; float radius; float opacity; };
struct DriftOut { float4 position [[position]]; float2 material; float2 point; };
struct FlakeOut { float4 position [[position]]; float2 uv; float opacity; };

float4 project(float2 point, constant FrameUniforms &frame) {
    return float4(point.x / frame.viewport.x * 2 - 1, 1 - point.y / frame.viewport.y * 2, 0, 1);
}

vertex DriftOut driftVertex(uint id [[vertex_id]], const device SnowVertex *vertices [[buffer(0)]],
                            constant FrameUniforms &frame [[buffer(1)]]) {
    SnowVertex v = vertices[id];
    return { project(v.position, frame), v.material, v.position };
}

fragment half4 driftFragment(DriftOut in [[stage_in]]) {
    float shade = smoothstep(0.0, 1.0, in.material.x);
    float grain = fract(52.9829189 * fract(dot(in.point, float2(0.06711056, 0.00583715))));
    half3 color = mix(half3(0.76, 0.84, 0.93), half3(0.99, 0.995, 1.0), half(shade));
    color += half((grain - 0.5) * 0.012);
    half alpha = half(in.material.y);
    return half4(color * alpha, alpha);
}

vertex FlakeOut flakeVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                            const device ParticleInstance *particles [[buffer(0)]],
                            constant FrameUniforms &frame [[buffer(1)]]) {
    const float2 corners[6] = { {-1,-1}, {1,-1}, {-1,1}, {1,-1}, {1,1}, {-1,1} };
    ParticleInstance p = particles[instance];
    float2 uv = corners[id];
    return { project(p.position + uv * (p.radius + 0.6), frame), uv, p.opacity };
}

fragment half4 flakeFragment(FlakeOut in [[stage_in]]) {
    float distance = length(in.uv);
    half alpha = half((1 - smoothstep(0.30, 1.0, distance)) * in.opacity);
    return half4(half3(0.96, 0.98, 1.0) * alpha, alpha);
}

struct BallInstance { float2 position; float radius; float kind; };
struct BallOut { float4 position [[position]]; float2 uv; float kind; float pixel; };

vertex BallOut ballVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                          const device BallInstance *balls [[buffer(0)]],
                          constant FrameUniforms &frame [[buffer(1)]]) {
    const float2 corners[6] = { {-1,-1}, {1,-1}, {-1,1}, {1,-1}, {1,1}, {-1,1} };
    BallInstance b = balls[instance];
    float2 uv = corners[id] * 1.08;
    return { project(b.position + uv * b.radius, frame), uv, b.kind, 1.0 / max(1.0, b.radius) };
}

fragment half4 ballFragment(BallOut in [[stage_in]]) {
    float edge = in.pixel * 0.9;
    if (in.kind > 1.5) {
        // Carrot nose: a cone pointing right, from a round base to a tip.
        float along = (in.uv.x + 1) * 0.5;
        float half_width = mix(0.42, 0.0, along);
        float inside = min(half_width - abs(in.uv.y), min(in.uv.x + 1, 1 - in.uv.x));
        half alpha = half(smoothstep(-edge, edge, inside));
        half3 color = mix(half3(0.95, 0.47, 0.10), half3(0.80, 0.33, 0.06), half(smoothstep(-0.1, 0.4, in.uv.y)));
        return half4(color * alpha, alpha);
    }
    float distance = length(in.uv);
    half alpha = half(1 - smoothstep(1 - edge, 1 + edge, distance));
    if (in.kind > 0.5) {
        half3 coal = mix(half3(0.20, 0.21, 0.24), half3(0.07, 0.07, 0.09), half(smoothstep(0.0, 1.0, distance)));
        return half4(coal * alpha, alpha);
    }
    // Packed snow lit from the upper left, with the same cool shade as the caps.
    float3 normal = float3(in.uv, sqrt(max(0.0, 1 - min(1.0, distance * distance))));
    float light = clamp(dot(normal, normalize(float3(-0.45, -0.65, 0.62))), 0.0, 1.0);
    float grain = fract(52.9829189 * fract(dot(in.position.xy, float2(0.06711056, 0.00583715))));
    half3 color = mix(half3(0.70, 0.79, 0.90), half3(0.99, 0.995, 1.0), half(smoothstep(0.05, 0.85, light)));
    color = mix(color, half3(0.62, 0.72, 0.86), half(smoothstep(0.82, 1.0, distance) * 0.55));
    color += half((grain - 0.5) * 0.02);
    return half4(color * alpha, alpha);
}

struct SpriteOut { float4 position [[position]]; float2 uv; float opacity; };

// A chosen picture in place of each flake: larger, and spinning at its own steady rate.
vertex SpriteOut spriteVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                              const device ParticleInstance *particles [[buffer(0)]],
                              constant FrameUniforms &frame [[buffer(1)]]) {
    const float2 corners[6] = { {-1,-1}, {1,-1}, {-1,1}, {1,-1}, {1,1}, {-1,1} };
    ParticleInstance p = particles[instance];
    float seed = fract(sin(float(instance) * 12.9898) * 43758.5453);
    float turn = (fract(seed * 7.31) < 0.5 ? -1.0 : 1.0) * (0.5 + seed * 1.9);
    float angle = seed * 6.2831853 + frame.time * turn;
    float2 corner = corners[id];
    float c = cos(angle), s = sin(angle);
    float2 rotated = float2(corner.x * c - corner.y * s, corner.x * s + corner.y * c);
    float size = 5.0 + p.radius * 4.5;
    return { project(p.position + rotated * size, frame), corner * 0.5 + 0.5, mix(0.8, 1.0, p.opacity) };
}

fragment half4 spriteFragment(SpriteOut in [[stage_in]], texture2d<half> picture [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, mip_filter::linear, address::clamp_to_edge);
    return picture.sample(smooth, in.uv) * half(in.opacity);
}
