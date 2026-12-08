// The lit edge of a glass panel, drawn over it: a thin bright line along
// the edge, brightest where it faces the light (top left) and again
// opposite, a soft glow just inside it and a faint sheen over the top.
// For panels with nothing of the app's own behind them, such as the page
// in Liquid glass. GlassRim.qml drives it.
//
// Qt loads the compiled glassrim.frag.qsb; after changing this file, make
// it again with Qt's shader tool:
//
//     pyside6-qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o glassrim.frag.qsb glassrim.frag
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;      // the panel's size, in pixels
    float radius;   // its corner radius, in pixels
    float bezel;    // how far in the glow reaches, in pixels
    float rim;      // how bright; 0: not at all
    float dark;     // 1 on dark themes, where the light is softer
};

float roundedBox(vec2 p, vec2 halfSize, float r) {
    vec2 q = abs(p) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
    vec2 halfSize = size * 0.5;
    vec2 p = qt_TexCoord0 * size - halfSize;
    float r = min(radius, min(halfSize.x, halfSize.y));
    float d = roundedBox(p, halfSize, r);
    float inside = clamp(0.5 - d, 0.0, 1.0);
    if (inside <= 0.0) {
        fragColor = vec4(0.0);
        return;
    }
    vec2 e = vec2(0.5, 0.0);
    vec2 n = vec2(roundedBox(p + e.xy, halfSize, r) - roundedBox(p - e.xy, halfSize, r),
                  roundedBox(p + e.yx, halfSize, r) - roundedBox(p - e.yx, halfSize, r));
    n = dot(n, n) > 0.0 ? normalize(n) : vec2(0.0);
    float depth = clamp(-d / max(bezel, 1.0), 0.0, 1.0);

    vec2 light = normalize(vec2(-0.55, -0.85));
    float facing = pow(max(dot(n, light), 0.0), 1.5) + 0.6 * pow(max(dot(n, -light), 0.0), 2.0);
    float line = 1.0 - smoothstep(0.0, 1.6, -d);
    float glow = pow(1.0 - depth, 3.0) * 0.10;
    float sheen = (1.0 - smoothstep(0.0, 0.3, qt_TexCoord0.y)) * 0.05;
    float strength = mix(0.9, 0.5, dark);
    float a = clamp(rim * strength * (line * (0.3 + 0.7 * facing) + glow + sheen), 0.0, 1.0);
    fragColor = vec4(a) * inside * qt_Opacity;  // white, premultiplied
}
