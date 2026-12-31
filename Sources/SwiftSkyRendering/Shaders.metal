// swiftSky shaders.
//
// Draws per frame, in one pass and in this order (007 FR-009, 014 FR-009): the background, the
// bodies, the order overlay while an order is flown, the ship, then any text.
//
// The background is the space image (SKY-35, `swiftsky_background_fragment`). Under `--no-background`,
// instrumented builds draw a full-screen quad filled black instead. That quad is trivial by
// design: the point of 001 FR-002a is that a real draw path exists and is exercised. A pass that merely
// cleared the surface would leave shader compilation, pipeline-state creation, geometry binding and
// draw submission untested. Its vertex positions arrive in clip space, so a surface resize changes the
// viewport and nothing else. There is no resize-time geometry update to get wrong (research.md R11).

#include <metal_stdlib>
using namespace metal;

namespace swiftsky {

/// One corner of the full-screen quad. Mirrors `FullscreenQuad.Vertex` on the Swift side — the two
/// layouts must stay in step.
struct Vertex {
    float2 position;
};

struct RasterizerData {
    float4 position [[position]];
};

}  // namespace swiftsky

vertex swiftsky::RasterizerData swiftsky_quad_vertex(
    uint vertexID [[vertex_id]],
    const device swiftsky::Vertex *vertices [[buffer(0)]])
{
    swiftsky::RasterizerData out;
    out.position = float4(vertices[vertexID].position, 0.0, 1.0);
    return out;
}

/// Opaque black in the surface's sRGB space — FR-002 and FR-002c.
///
/// The colour is a rendering-layer concern and is deliberately hardcoded here. It must NOT be driven
/// by simulation state: FR-012b forbids presentation concepts from crossing the layer boundary, and
/// the tick count the renderer receives must never affect what is visible.
fragment float4 swiftsky_quad_fragment(swiftsky::RasterizerData in [[stage_in]])
{
    return float4(0.0, 0.0, 0.0, 1.0);
}

/// The jump transition's black fade (029 FR-006): the same quad, alpha from the
/// simulation state's jump progress, blended over the world. Reduce Motion's
/// transition is this fade alone.
fragment float4 swiftsky_fade_fragment(
    swiftsky::RasterizerData in [[stage_in]],
    constant float &alpha [[buffer(0)]])
{
    return float4(0.0, 0.0, 0.0, alpha);
}

// MARK: - Text (002-metal-text-rendering)
//
// One instanced draw per frame: each instance is one character, expanded here into a quad the size of
// one atlas cell. Positions arrive already snapped to whole surface pixels and the atlas is sampled
// with nearest filtering, so each atlas texel lands on exactly one surface pixel — nothing is
// resampled, which is what keeps text as sharp as the system's own (FR-009, research.md R3).

namespace swiftsky {

/// One character. Mirrors `GlyphInstance` on the Swift side byte for byte — 8 bytes.
struct GlyphInstance {
    ushort x;
    ushort y;
    ushort cell;
    ushort padding;
};

/// Per-draw constants, passed with `setVertexBytes`. Mirrors `TextRenderer.Uniforms`.
struct TextUniforms {
    float2 viewportPixels;
    float2 cellPixels;
    uint atlasColumns;
    uint padding;
};

struct TextRasterizerData {
    float4 position [[position]];
    float2 texel;
};

}  // namespace swiftsky

vertex swiftsky::TextRasterizerData swiftsky_text_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    const device swiftsky::GlyphInstance *instances [[buffer(0)]],
    constant swiftsky::TextUniforms &uniforms [[buffer(1)]])
{
    const swiftsky::GlyphInstance glyph = instances[instanceID];

    // Triangle-strip corners: (0,0) (1,0) (0,1) (1,1), in cell units, y down.
    const float2 corner = float2(vertexID & 1, vertexID >> 1);

    const float2 pixel = float2(glyph.x, glyph.y) + corner * uniforms.cellPixels;
    const float2 cellOrigin = float2(glyph.cell % uniforms.atlasColumns, glyph.cell / uniforms.atlasColumns)
                              * uniforms.cellPixels;

    swiftsky::TextRasterizerData out;
    // Surface pixels (y down) to clip space (y up).
    out.position = float4(pixel.x / uniforms.viewportPixels.x * 2.0 - 1.0,
                          1.0 - pixel.y / uniforms.viewportPixels.y * 2.0,
                          0.0, 1.0);
    out.texel = cellOrigin + corner * uniforms.cellPixels;
    return out;
}

/// White text, premultiplied. The atlas holds coverage written as Core Graphics blends — in encoded
/// space — while this sRGB surface blends in linear space. Decoding the coverage first makes text over
/// black match the system's rendering exactly; used as-is, anti-aliased edges come out brighter and
/// the text looks bold (research.md R4, SC-001).
fragment float4 swiftsky_text_fragment(
    swiftsky::TextRasterizerData in [[stage_in]],
    texture2d<float> atlas [[texture(0)]])
{
    constexpr sampler nearest(coord::pixel, filter::nearest, address::clamp_to_zero);
    const float coverage = atlas.sample(nearest, in.texel).r;
    const float a = coverage <= 0.04045 ? coverage / 12.92 : pow((coverage + 0.055) / 1.055, 2.4);
    return float4(a, a, a, a);
}

// MARK: - Ship sprite (007-ship-sprite-rendering)
//
// One textured quad: the ship image, blended over the black background. The four corners arrive
// already placed, in clip space, from `ShipSpritePlacement`. This shader does no placement maths of its
// own, so the tested corners are the drawn corners (007 research R5).
//
// Colour (research R3): the texture is premultiplied, sRGB-encoded RGBA8 in an `rgba8Unorm_srgb`
// texture, so sampling decodes the colour to linear and leaves alpha alone. Blended `one` /
// `oneMinusSourceAlpha` into the sRGB surface, a pixel over black stores exactly the encoded α·c that
// Core Graphics gives when it draws the image over black.
//
// Filtering (research R4): trilinear over a mip chain built once at start-up. At 2× and quarter turns,
// surface pixel centres fall on texel centres, so each texel lands on exactly one pixel. At 1× the
// 40 × 40 level is read, so a turning ship does not shimmer. Outside the image the sample is
// transparent, so the quad's edge never shows.

namespace swiftsky {

struct SpriteRasterizerData {
    float4 position [[position]];
    float2 uv;
};

}  // namespace swiftsky

/// Corners in triangle-strip order: bottom-left, bottom-right, top-left, top-right. That matches
/// `ShipSpritePlacement.clipCorners`. The image's top row is v = 0.
vertex swiftsky::SpriteRasterizerData swiftsky_sprite_vertex(
    uint vertexID [[vertex_id]],
    constant float2 *corners [[buffer(0)]])
{
    swiftsky::SpriteRasterizerData out;
    out.position = float4(corners[vertexID], 0.0, 1.0);
    out.uv = float2(vertexID & 1, 1 - (vertexID >> 1));
    return out;
}

/// The premultiplied sample, as is. The blend state does the rest.
fragment float4 swiftsky_sprite_fragment(
    swiftsky::SpriteRasterizerData in [[stage_in]],
    texture2d<float> image [[texture(0)]])
{
    constexpr sampler trilinear(filter::linear, mip_filter::linear, address::clamp_to_zero);
    return image.sample(trilinear, in.uv);
}

/// The space background (SKY-35): opaque, drawn with the sprite vertex shader. Clamped to the edge, so
/// the image's border never mixes with transparent black at the surface's edge.
fragment float4 swiftsky_background_fragment(
    swiftsky::SpriteRasterizerData in [[stage_in]],
    texture2d<float> image [[texture(0)]])
{
    constexpr sampler trilinear(filter::linear, mip_filter::linear, address::clamp_to_edge);
    return image.sample(trilinear, in.uv);
}

// MARK: - Order overlay (014-order-overlay, 026-dock-order)
//
// Instanced draws while an order is flown: the planned path's line, one quad per segment, then the
// rings — the destination marker and the ship highlight, one quad each — or, for a dock order, the
// highlight ring plus the marker's eight bracket arms (026 research R7). One fragment shader covers
// them all from a distance field (research R4): the distance d from the pixel centre to the segment
// p0 → p1, and coverage halfWidth + 0.5 − |d − radius|, clamped to 0…1 — a one-pixel anti-aliased
// edge. A line segment has radius 0, which makes it a capsule with round ends; a ring has
// p0 = p1. Everything arrives in surface pixels from `OrderOverlay`, +y down, which is also what
// `[[position]]` gives the fragment shader, so the shape is drawn where the tests put it.
//
// Blending is `max`, not "over" (research R5): consecutive capsules overlap at every joint, and "over"
// would brighten each overlap. `max` agrees with "over" only on black; over the space background
// (SKY-35) a line shows where it is brighter than the image.

namespace swiftsky {

/// Mirrors `OrderOverlayUniforms` on the Swift side — 32 bytes.
struct OverlayUniforms {
    float2 surfacePixels;
    float lineHalfWidth;
    float unused;
    float4 colour;  // linear, premultiplied
};

/// Mirrors `OrderOverlayRing` on the Swift side — 16 bytes.
struct OverlayRing {
    float2 centre;
    float radius;
    float halfWidth;
};

/// Mirrors `OrderOverlayBrackets` on the Swift side — 24 bytes.
struct OverlayBrackets {
    float2 centre;
    float halfExtent;
    float armLength;
    float halfWidth;
};

struct OverlayRasterizerData {
    float4 position [[position]];
    float2 p0 [[flat]];
    float2 p1 [[flat]];
    float radius [[flat]];
    float halfWidth [[flat]];
};

/// Surface pixels (+y down) → clip space (edges at ±1, +y up).
inline float4 overlayClip(float2 pixel, float2 surface) {
    return float4(pixel.x / surface.x * 2.0 - 1.0, 1.0 - pixel.y / surface.y * 2.0, 0.0, 1.0);
}

}  // namespace swiftsky

/// Instance i is the segment points[i] → points[i + 1], as a quad grown by the half width plus one
/// pixel on every side. Vertex order for the strip: start −n, start +n, end −n, end +n.
vertex swiftsky::OverlayRasterizerData swiftsky_overlay_line_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant float2 *points [[buffer(0)]],
    constant swiftsky::OverlayUniforms &uniforms [[buffer(1)]])
{
    const float2 a = points[instanceID];
    const float2 b = points[instanceID + 1];
    const float2 delta = b - a;
    const float len = length(delta);
    const float2 along = len > 0.0 ? delta / len : float2(1.0, 0.0);
    const float2 across = float2(-along.y, along.x);
    const float reach = uniforms.lineHalfWidth + 1.0;

    const float2 end = (vertexID & 2) ? b + along * reach : a - along * reach;
    const float2 corner = end + across * ((vertexID & 1) ? reach : -reach);

    swiftsky::OverlayRasterizerData out;
    out.position = swiftsky::overlayClip(corner, uniforms.surfacePixels);
    out.p0 = a;
    out.p1 = b;
    out.radius = 0.0;
    out.halfWidth = uniforms.lineHalfWidth;
    return out;
}

/// Instance i is rings[i], as a square of half side radius + half width + one pixel.
vertex swiftsky::OverlayRasterizerData swiftsky_overlay_ring_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant swiftsky::OverlayRing *rings [[buffer(0)]],
    constant swiftsky::OverlayUniforms &uniforms [[buffer(1)]])
{
    const swiftsky::OverlayRing ring = rings[instanceID];
    const float reach = ring.radius + ring.halfWidth + 1.0;
    const float2 corner = ring.centre + float2((vertexID & 1) ? reach : -reach, (vertexID & 2) ? reach : -reach);

    swiftsky::OverlayRasterizerData out;
    out.position = swiftsky::overlayClip(corner, uniforms.surfacePixels);
    out.p0 = ring.centre;
    out.p1 = ring.centre;
    out.radius = ring.radius;
    out.halfWidth = ring.halfWidth;
    return out;
}

/// The dock marker: instance i of 8 is one bracket arm — the horizontal arms (i & 4 == 0) or the
/// vertical arms (i & 4 == 4) of the four corners — drawn as a capsule around the arm's segment,
/// grown by the half width plus one pixel on every side like the line's segments (026 FR-011,
/// research R7, contract C18). The corner's x sign is bit 0, its y sign bit 1 (− then +, in
/// surface pixels, +y down); every arm runs `armLength` **inward** from its corner along the box's
/// edge — towards −sx horizontally, towards −sy vertically — so each corner is an L that opens
/// towards the box's centre.
vertex swiftsky::OverlayRasterizerData swiftsky_overlay_brackets_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant swiftsky::OverlayBrackets &brackets [[buffer(0)]],
    constant swiftsky::OverlayUniforms &uniforms [[buffer(1)]])
{
    const float2 sign = float2((instanceID & 1) ? 1.0 : -1.0, (instanceID & 2) ? 1.0 : -1.0);
    const float2 cornerPoint = brackets.centre + sign * brackets.halfExtent;
    const float2 b = (instanceID & 4)
        ? cornerPoint + float2(0.0, -sign.y * brackets.armLength)
        : cornerPoint + float2(-sign.x * brackets.armLength, 0.0);

    const float2 a = cornerPoint;
    const float2 delta = b - a;
    const float len = length(delta);
    const float2 along = len > 0.0 ? delta / len : float2(1.0, 0.0);
    const float2 across = float2(-along.y, along.x);
    const float reach = brackets.halfWidth + 1.0;

    const float2 end = (vertexID & 2) ? b + along * reach : a - along * reach;
    const float2 corner = end + across * ((vertexID & 1) ? reach : -reach);

    swiftsky::OverlayRasterizerData out;
    out.position = swiftsky::overlayClip(corner, uniforms.surfacePixels);
    out.p0 = a;
    out.p1 = b;
    out.radius = 0.0;
    out.halfWidth = brackets.halfWidth;
    return out;
}

/// The style colour times the shape's coverage of this pixel, premultiplied.
fragment float4 swiftsky_overlay_fragment(
    swiftsky::OverlayRasterizerData in [[stage_in]],
    constant swiftsky::OverlayUniforms &uniforms [[buffer(0)]])
{
    const float2 p = in.position.xy;
    const float2 segment = in.p1 - in.p0;
    const float lengthSquared = dot(segment, segment);
    const float t = lengthSquared > 0.0 ? clamp(dot(p - in.p0, segment) / lengthSquared, 0.0, 1.0) : 0.0;
    const float d = distance(p, in.p0 + segment * t);
    const float coverage = clamp(in.halfWidth + 0.5 - abs(d - in.radius), 0.0, 1.0);
    return uniforms.colour * coverage;
}

// MARK: - Debug world grid (023-camera-follows-ship)
//
// One fullscreen draw in instrumented builds only, over the background and under the order overlay,
// the ship and the text. SwiftPM compiles this file into the one shared metallib for every build, so
// the function itself cannot be compiled out; in non-instrumented builds it is dead code — its
// pipeline, its draw call and the launch argument that asks for it all live under
// `#if SWIFTSKY_INSTRUMENTATION` on the Swift side, so nothing reaches it (023 research R7, plan
// Complexity Tracking, quickstart check 10b).
//
// The grid is world-fixed by construction: the uniforms carry the camera — the world point at
// surface pixel (0, 0) and the world units per pixel — so the lines stay put in the world while the
// camera moves, which is the scrolling effect the feature needs (023 research R7, contract C20).

namespace swiftsky {

/// Mirrors `GridUniforms` on the Swift side — 16 bytes.
struct GridUniforms {
    float2 origin;             // the world point at surface pixel (0, 0)
    float worldUnitsPerPixel;  // 1 / backingScale
    float spacingWorldUnits;   // one line every this many world units
};

}  // namespace swiftsky

/// A faint grid of one-pixel antialiased lines at multiples of the spacing, blended over the black
/// background with premultiplied "over" (`one` / `oneMinusSourceAlpha`). Per pixel: the pixel's world
/// point from the uniforms, then the distance to the nearest multiple of the spacing on each axis;
/// `fwidth` converts that distance to pixels, so the line is one pixel wide on every display —
/// half-covered half a pixel from the grid position, gone a pixel out, the overlay's
/// `halfWidth + 0.5 − |d − radius|` with a half width of 0.5 px (014 research R4, 023 research R7).
fragment float4 swiftsky_debug_grid_fragment(
    swiftsky::RasterizerData in [[stage_in]],
    constant swiftsky::GridUniforms &uniforms [[buffer(0)]])
{
    // Framebuffer coordinates: pixel (0, 0) is `origin`, +x right, +y down — against the world's +y
    // up, hence the flipped y.
    const float2 world = uniforms.origin + float2(in.position.x, -in.position.y) * uniforms.worldUnitsPerPixel;

    // The distance to the nearest multiple of the spacing on each axis, in world units.
    const float2 spacing = float2(uniforms.spacingWorldUnits);
    const float2 delta = abs(world - spacing * floor(world / spacing + 0.5));

    // `fwidth` gives the world units one pixel covers on each axis: the distance in pixels.
    const float2 pixelDelta = delta / fwidth(world);
    const float2 coverage = clamp(0.5 + 0.5 - pixelDelta, 0.0, 1.0);
    const float line = max(coverage.x, coverage.y);

    // Faint grey, sRGB (0.55, 0.55, 0.60) at 25 % strength: decoded to linear, premultiplied by
    // both the strength and the line's coverage, as the sRGB surface blends — the same conversion
    // the grid's style constant on the Swift side records (023 research R8, 014 research R5). The
    // 16-byte uniforms have no room for a colour, so the values are baked in here.
    const float3 encoded = float3(0.55, 0.55, 0.60);
    const float strength = 0.25;
    const float3 linear = select(encoded / 12.92, pow((encoded + 0.055) / 1.055, 2.4), encoded > 0.04045);
    return float4(linear * strength * line, strength * line);
}

// MARK: - Engine flames (031-engine-thrusters, SKY-41)
//
// One instanced draw of at most three procedural plumes — the main engine and one
// rotation-thruster pair — over the background and bodies, under the ship sprite.
// Each instance is a quad from its nozzle along its jet direction; the fragment
// shapes a teardrop: narrow at the nozzle, widest a third along, tapering to the
// tip, white-hot core cooling to orange at the edge. Flicker is a function of
// the frame time, scaled by the uniforms' flicker amount — zero under Reduce
// Motion, which steadies the plume without changing shape or intensity.

namespace swiftsky {

/// Mirrors `EngineFlameInstance` on the Swift side — 32 bytes.
struct FlameInstance {
    float2 origin;     // nozzle, surface pixels, +y down
    float2 direction;  // unit jet direction, surface pixels
    float length;      // pixels
    float halfWidth;   // pixels
    float intensity;   // 0...1
    float seed;
};

/// Mirrors `EngineFlameUniforms` on the Swift side — 16 bytes.
struct FlameUniforms {
    float2 surfacePixels;
    float time;
    float flicker;  // 1 normally, 0 under Reduce Motion
};

struct FlameRasterizerData {
    float4 position [[position]];
    float along;       // 0 at the nozzle, 1 at the tip
    float across;      // -1...1 across the quad
    float intensity [[flat]];
    float seed [[flat]];
};

}  // namespace swiftsky

/// Instance i is flames[i], as a quad from the nozzle to the tip, grown by the
/// half width across. Vertex order for the strip: nozzle-across, nozzle+across,
/// tip-across, tip+across.
vertex swiftsky::FlameRasterizerData swiftsky_flame_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant swiftsky::FlameInstance *flames [[buffer(0)]],
    constant swiftsky::FlameUniforms &uniforms [[buffer(1)]])
{
    const swiftsky::FlameInstance flame = flames[instanceID];
    const float2 across = float2(-flame.direction.y, flame.direction.x);
    const float along = (vertexID & 2) ? 1.0 : 0.0;
    const float side = (vertexID & 1) ? 1.0 : -1.0;
    const float2 pixel = flame.origin + flame.direction * (along * flame.length)
        + across * (side * flame.halfWidth);

    swiftsky::FlameRasterizerData out;
    out.position = float4(pixel.x / uniforms.surfacePixels.x * 2.0 - 1.0,
                          1.0 - pixel.y / uniforms.surfacePixels.y * 2.0,
                          0.0, 1.0);
    out.along = along;
    out.across = side;
    out.intensity = flame.intensity;
    out.seed = flame.seed;
    return out;
}

/// The plume's colour at this pixel, premultiplied for "over" blending: the
/// teardrop profile times a hot-core gradient, flickering unless steadied. The
/// alpha covers more than the light it adds, so the dim edge darkens what is
/// behind and outlines the plume over the nearly white star (research R5).
fragment float4 swiftsky_flame_fragment(
    swiftsky::FlameRasterizerData in [[stage_in]],
    constant swiftsky::FlameUniforms &uniforms [[buffer(0)]])
{
    const float along = clamp(in.along, 0.0, 1.0);
    // Teardrop half-width profile: rises fast from the nozzle, tapers to the tip.
    const float profile = sin(3.14159265 * pow(along, 0.65));
    const float edge = 1.0 - abs(in.across) / max(profile, 0.001);
    const float body = smoothstep(0.0, 0.55, edge) * (1.0 - along * 0.55);
    const float flicker = 1.0 + uniforms.flicker * 0.14
        * sin(uniforms.time * 43.0 + in.seed + along * 11.0)
        * sin(uniforms.time * 29.0 + in.seed * 1.7);
    const float strength = body * flicker * (0.35 + 0.65 * in.intensity);
    // White-hot at the core, through yellow and orange to deep red at the edge.
    const float heat = clamp(edge * 1.4 - along * 0.45, 0.0, 1.0);
    const float3 colour = mix(float3(0.85, 0.22, 0.03),
                              mix(float3(1.0, 0.55, 0.10), float3(1.0, 0.95, 0.80), heat),
                              heat);
    const float coverage = saturate(strength * 2.5);
    return float4(colour * strength, coverage);
}

// MARK: - Off-screen arrow (034-central-planet-arrow)
//
// One triangle, shown only while the central planet's disc is entirely off
// screen (034 FR-003): the tip on the line from the surface centre to the
// planet, pointing along it. Vertices arrive in surface pixels from
// `OffScreenArrowPlacement`, +y down; the fragment is the flat premultiplied
// colour from the uniforms, blended "over".

namespace swiftsky {

/// Mirrors `OffScreenArrowUniforms` on the Swift side — 32 bytes.
struct ArrowUniforms {
    float2 surfacePixels;
    float2 unused;
    float4 colour;  // premultiplied
};

}  // namespace swiftsky

vertex swiftsky::RasterizerData swiftsky_arrow_vertex(
    uint vertexID [[vertex_id]],
    constant float2 *vertices [[buffer(0)]],
    constant swiftsky::ArrowUniforms &uniforms [[buffer(1)]])
{
    const float2 pixel = vertices[vertexID];
    swiftsky::RasterizerData out;
    out.position = float4(pixel.x / uniforms.surfacePixels.x * 2.0 - 1.0,
                          1.0 - pixel.y / uniforms.surfacePixels.y * 2.0,
                          0.0, 1.0);
    return out;
}

fragment float4 swiftsky_arrow_fragment(
    swiftsky::RasterizerData in [[stage_in]],
    constant swiftsky::ArrowUniforms &uniforms [[buffer(0)]])
{
    return uniforms.colour;
}

// MARK: - Shots, hit flashes, canisters and explosions (SKY-62, SKY-64)
//
// One instanced draw: the shots, then the flashes over them. Each instance is a square image placed by
// `ProjectilePlacement`, in surface pixels, +y down.

namespace swiftsky {

/// Mirrors `ShotInstance` on the Swift side — 16 bytes.
struct ShotInstance {
    float2 centre;
    float2 up;  // centre to the middle of the top edge
};

/// Mirrors `HitFlashInstance` on the Swift side — 24 bytes.
struct HitFlashInstance {
    float2 centre;
    float2 up;
    float opacity;
    float kind;  // a ProjectileKind
};

/// Mirrors `ProjectileUniforms` on the Swift side — 16 bytes.
struct ProjectileUniforms {
    float2 surfacePixels;
    uint shotCount;
};

/// 0 is a shot, the rest `HitFlashKind`'s raw values.
enum ProjectileKind : int {
    shot = 0, shieldHit = 1, armourHit = 2, penetration = 3, canister = 4, explosion = 5
};

struct ProjectileRasterizerData {
    float4 position [[position]];
    float2 uv;
    float opacity [[flat]];
    int kind [[flat]];
};

}  // namespace swiftsky

/// Corners as `swiftsky_sprite_vertex`: bottom-left, bottom-right, top-left, top-right.
vertex swiftsky::ProjectileRasterizerData swiftsky_projectile_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant swiftsky::ShotInstance *shots [[buffer(0)]],
    constant swiftsky::HitFlashInstance *flashes [[buffer(1)]],
    constant swiftsky::ProjectileUniforms &uniforms [[buffer(2)]])
{
    swiftsky::ProjectileRasterizerData out;
    float2 centre, up;
    if (instanceID < uniforms.shotCount) {
        centre = shots[instanceID].centre;
        up = shots[instanceID].up;
        out.opacity = 1.0;
        out.kind = swiftsky::shot;
    } else {
        const swiftsky::HitFlashInstance flash = flashes[instanceID - uniforms.shotCount];
        centre = flash.centre;
        up = flash.up;
        out.opacity = flash.opacity;
        out.kind = int(flash.kind);
    }
    const float2 right = float2(-up.y, up.x);
    const float2 pixel = centre + ((vertexID & 1) ? right : -right) + ((vertexID & 2) ? up : -up);
    out.position = float4(pixel.x / uniforms.surfacePixels.x * 2.0 - 1.0,
                          1.0 - pixel.y / uniforms.surfacePixels.y * 2.0,
                          0.0, 1.0);
    out.uv = float2(vertexID & 1, 1 - (vertexID >> 1));
    return out;
}

/// Premultiplied, for "over" blending.
fragment float4 swiftsky_projectile_fragment(
    swiftsky::ProjectileRasterizerData in [[stage_in]],
    texture2d<float> shotImage [[texture(0)]],
    texture2d<float> hitImage [[texture(1)]],
    texture2d<float> canisterImage [[texture(2)]],
    texture2d<float> explosionImage [[texture(3)]])
{
    constexpr sampler trilinear(filter::linear, mip_filter::linear, address::clamp_to_zero);
    // All sampled before branching: the mip level needs neighbouring pixels to sample too.
    const float4 bolt = shotImage.sample(trilinear, in.uv);
    const float4 burst = hitImage.sample(trilinear, in.uv);
    const float4 canister = canisterImage.sample(trilinear, in.uv);
    const float4 explosion = explosionImage.sample(trilinear, in.uv);
    switch (in.kind) {
        case swiftsky::shot:
            return bolt;
        case swiftsky::shieldHit: {
            const float radius = length(in.uv - 0.5) * 2.0;
            const float ring = 1.0 - smoothstep(0.0, 0.16, abs(radius - 0.82));
            const float coverage = saturate(ring + burst.a * 0.5);
            return float4(float3(0.25, 0.65, 1.0) * coverage, coverage) * in.opacity;
        }
        case swiftsky::armourHit: {
            // The image's top half faces the shooter; the plate lies across the middle.
            const float2 offset = abs(in.uv - float2(0.5, 0.53));
            const float plate = (1.0 - smoothstep(0.025, 0.05, offset.y)) * (1.0 - smoothstep(0.32, 0.4, offset.x));
            const float coverage = max(plate, in.uv.y < 0.53 ? burst.a : 0.0);
            return float4(float3(0.85, 0.9, 0.95) * coverage, coverage) * in.opacity;
        }
        case swiftsky::canister:
            return canister * in.opacity;
        case swiftsky::explosion:
            return explosion * in.opacity;
        case swiftsky::penetration:
        default:
            return burst * in.opacity;
    }
}
