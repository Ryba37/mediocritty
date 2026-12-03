#include <metal_stdlib>
using namespace metal;

// GAMMA_BLEND: transparent window, non-sRGB target, so colors are encoded
// here and the fixed-function blend runs in gamma space like WindowServer
#ifdef GAMMA_BLEND
inline float3 out_rgb(float3 c) {
    return select(1.055 * pow(c, 1.0 / 2.4) - 0.055, c * 12.92, c <= 0.0031308);
}
#else
inline float3 out_rgb(float3 c) { return c; }
#endif

struct VsOut {
    float4 position [[position]];
    float4 color;
    // pixel x from the rect's left edge, not wrapped: a wrap here would only
    // happen at the corners, every corner of a whole-cell rect wraps to 0,
    // and the interpolated value is 0 across the whole quad
    float rect_x;
    // pixel y within this instance's own rect, 0 at the rect's top
    float local_y;
    float rect_height [[flat]];
    uint style [[flat]];
};

struct Uniforms {
    float2 cell;
    float2 screen;
    float2 atlas;
    uint cols;
    uint pad;
    float gamma;
    float contrast;
    float2 emoji_atlas;
    uint emoji_cols;
    uint emoji_pad;
    float underline_thickness;
    uint underline_pad;
};

struct UnderlineInstance {
    float4 color;
    float2 offset;
    float2 size;
    uint style;
    uint pad0;
    uint pad1;
    uint pad2;
};

constant uint STYLE_STRAIGHT = 0u;
constant uint STYLE_UNDERCURL = 1u;
constant uint STYLE_DOTTED = 2u;
constant uint STYLE_DASHED = 3u;
constant float PI = 3.14159265;

vertex VsOut vs_underline(uint vid [[vertex_id]],
                          uint iid [[instance_id]],
                          constant float2* positions [[buffer(0)]],
                          constant UnderlineInstance* instances [[buffer(1)]],
                          constant Uniforms& u [[buffer(3)]]) {
    VsOut out;

    UnderlineInstance inst = instances[iid];
    float2 local = positions[vid];

    float2 px = (inst.offset + local * inst.size) * u.cell;
    float2 ndc = px / u.screen * 2 - 1;

    out.position = float4(ndc.x, -ndc.y, 0.0, 1.0);
    out.color = float4(out_rgb(inst.color.rgb), inst.color.a);
    out.style = inst.style;
    out.rect_x = local.x * inst.size.x * u.cell.x;
    out.local_y = local.y * inst.size.y * u.cell.y;
    out.rect_height = inst.size.y * u.cell.y;
    return out;
}

// pixel x within its own cell, so the pattern repeats per column even across
// a wide-char rect. wrapped per fragment, where the value is a real position
inline float cell_x(VsOut in, constant Uniforms& u) {
    return fmod(in.rect_x, u.cell.x);
}

// a squiggle: one full wave per cell, so it joins up across columns. the
// swing is whatever room the band leaves around the stroke. the distance to
// the curve is measured along its normal, not straight down, otherwise the
// steep parts of the wave come out thinner than the crests
float undercurl_alpha(VsOut in, constant Uniforms& u) {
    float t = u.underline_thickness;
    float amp = max(in.rect_height - t, 0.0) * 0.5;
    float k = 2.0 * PI / u.cell.x;
    float x = cell_x(in, u);

    float center = in.rect_height * 0.5 + amp * cos(x * k);
    float slope = -amp * k * sin(x * k);

    float dist = abs(in.local_y - center) / sqrt(1.0 + slope * slope) - t * 0.5;
    return clamp(0.5 - dist, 0.0, 1.0);
}

// round dots as wide as the band is tall. a whole number of them per cell,
// so the spacing stays even across column boundaries
float dotted_alpha(VsOut in, constant Uniforms& u) {
    float radius = max(in.rect_height * 0.5, 0.5);
    float n = max(floor(u.cell.x / (radius * 4.0) + 0.5), 1.0);
    float period = u.cell.x / n;

    float x = fmod(cell_x(in, u), period) - period * 0.5;
    float d = length(float2(x, in.local_y - in.rect_height * 0.5));
    return clamp(radius + 0.5 - d, 0.0, 1.0);
}

// a dash on each edge of the cell, gap in the middle. both halves are the
// same width, so neighbouring cells join into evenly sized dashes
float dashed_alpha(VsOut in, constant Uniforms& u) {
    float half_dash = max(floor(u.cell.x / 4.0 + 0.5), 1.0);
    float x = cell_x(in, u);
    bool in_dash = x < half_dash || x >= u.cell.x - half_dash;
    return in_dash ? 1.0 : 0.0;
}

fragment float4 fs_underline(VsOut in [[stage_in]], constant Uniforms& u [[buffer(3)]]) {
    float alpha = 1.0;

    if (in.style == STYLE_UNDERCURL) {
        alpha = undercurl_alpha(in, u);
    } else if (in.style == STYLE_DOTTED) {
        alpha = dotted_alpha(in, u);
    } else if (in.style == STYLE_DASHED) {
        alpha = dashed_alpha(in, u);
    }

    return float4(in.color.rgb, in.color.a * alpha);
}
