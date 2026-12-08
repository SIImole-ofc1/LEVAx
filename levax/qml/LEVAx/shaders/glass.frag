// Glass: what is behind a panel, blurred and tinted, for the see-through
// themes' menus and dialogs. In Liquid glass the edge also bends what is
// behind it, like the rim of a lens, splits its colours a little and
// catches the light. GlassSurface.qml drives it.
//
// Qt loads the compiled glass.frag.qsb; after changing this file, make it
// again with Qt's shader tool:
//
//     pyside6-qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o glass.frag.qsb glass.frag
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;         // the panel's size, in pixels
    float radius;      // its corner radius, in pixels
    float refraction;  // how far the edge moves what is behind, in pixels; 0: not at all
    float bezel;       // how far in from the edge it bends, in pixels
    float rim;         // how bright the lit edge is; 0: no light
    float dark;        // 1 on dark themes, where the light is softer
    vec4 tint;         // the glass's own colour, premultiplied
    vec4 base;         // solid, for where nothing of the app is behind
};

layout(binding = 1) uniform sampler2D blurred;  // what is behind, blurred

// Signed distance from p to the edge of a rounded box centred on 0:
// negative inside
float roundedBox(vec2 p, vec2 halfSize, float r) {
    vec2 q = abs(p) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
    vec2 halfSize = size * 0.5;
    vec2 p = qt_TexCoord0 * size - halfSize;
    float r = min(radius, min(halfSize.x, halfSize.y));
    float d = roundedBox(p, halfSize, r);
    float inside = clamp(0.5 - d, 0.0, 1.0);  // smooth over one pixel
    if (inside <= 0.0) {
        fragColor = vec4(0.0);
        return;
    }

    // Which way the edge faces, here
    vec2 e = vec2(0.5, 0.0);
    vec2 n = vec2(roundedBox(p + e.xy, halfSize, r) - roundedBox(p - e.xy, halfSize, r),
                  roundedBox(p + e.yx, halfSize, r) - roundedBox(p - e.yx, halfSize, r));
    n = dot(n, n) > 0.0 ? normalize(n) : vec2(0.0);
    // 0 at the edge, 1 from the bezel inwards
    float depth = clamp(-d / max(bezel, 1.0), 0.0, 1.0);

    vec4 back;
    if (refraction > 0.0) {
        // Near the edge, show what is a little further in, more so the
        // closer to the edge, and red a little further than blue
        vec2 shift = -n * refraction * (1.0 - depth) * (1.0 - depth) / size;
        vec4 green = texture(blurred, qt_TexCoord0 + shift);
        back = vec4(texture(blurred, qt_TexCoord0 + shift * 1.12).r, green.g,
                    texture(blurred, qt_TexCoord0 + shift * 0.88).b, green.a);
    } else {
        back = texture(blurred, qt_TexCoord0);
    }

    // The tinted glass over what is behind. The glass is solid: what is
    // drawn under it, sharp, mustn't show through, and the desktop can't
    // be blurred here, so base stands in for it.
    vec4 colour = tint + (1.0 - tint.a) * (back + (1.0 - back.a) * base);

    if (rim > 0.0) {
        // A thin bright line along the edge, brightest where it faces the
        // light (top left) and again opposite; a soft glow just inside; and
        // a faint sheen over the top
        vec2 light = normalize(vec2(-0.55, -0.85));
        float facing = pow(max(dot(n, light), 0.0), 1.5) + 0.6 * pow(max(dot(n, -light), 0.0), 2.0);
        float line = 1.0 - smoothstep(0.0, 1.6, -d);
        float glow = pow(1.0 - depth, 3.0) * 0.12;
        float sheen = (1.0 - smoothstep(0.0, 0.45, qt_TexCoord0.y)) * 0.06;
        float strength = mix(1.0, 0.6, dark);
        float light_ = clamp(rim * strength * (line * (0.3 + 0.7 * facing) + glow + sheen), 0.0, 1.0);
        colour.rgb = mix(colour.rgb, vec3(colour.a), light_);
    }

    fragColor = colour * inside * qt_Opacity;
}
