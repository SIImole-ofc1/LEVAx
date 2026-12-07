// Aurora: curtains of soft light that hang from one edge and flow sideways,
// after the Aurora component of React Bits (MIT). Aurora.qml drives it.
//
// Qt loads the compiled aurora.frag.qsb; after changing this file, make it
// again with Qt's shader tool:
//
//     pyside6-qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 -o aurora.frag.qsb aurora.frag
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 resolution;   // the item's size
    float time;        // seconds, sped up or slowed down by Aurora.qml
    vec3 stop0;        // three colours, left to right, as OKLCH
    vec3 stop1;
    vec3 stop2;
    float shaderAmplitude;  // how tall the waves along the edge are
    float blend;       // how softly the edge fades out, 0 to 1
    float shaderReach;      // how far the light reaches in, 0 to 1
    float waveScale;   // lower: broader, calmer waves
    float glow;        // how far the light spills past the edge
    float brightness;
    float layers;      // 1 to 3 curtains
    float flip;        // 0: hangs from the top; 1: rises from the bottom
    float reveal;      // 0 to 1, as it unfurls
    float lightMode;   // 1: soft pastel light, for light backgrounds
};

vec3 permute(vec3 x) {
    return mod(((x * 34.0) + 1.0) * x, 289.0);
}

float snoise(vec2 v) {
    const vec4 C = vec4(0.211324865405187, 0.366025403784439, -0.577350269189626, 0.024390243902439);
    vec2 i = floor(v + dot(v, C.yy));
    vec2 x0 = v - i + dot(i, C.xx);
    vec2 i1 = (x0.x > x0.y) ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
    vec4 x12 = x0.xyxy + C.xxzz;
    x12.xy -= i1;
    i = mod(i, 289.0);
    vec3 p = permute(permute(i.y + vec3(0.0, i1.y, 1.0)) + i.x + vec3(0.0, i1.x, 1.0));
    vec3 m = max(0.5 - vec3(dot(x0, x0), dot(x12.xy, x12.xy), dot(x12.zw, x12.zw)), 0.0);
    m = m * m;
    m = m * m;
    vec3 x = 2.0 * fract(p * C.www) - 1.0;
    vec3 h = abs(x) - 0.5;
    vec3 ox = floor(x + 0.5);
    vec3 a0 = x - ox;
    m *= 1.79284291400159 - 0.85373472095314 * (a0 * a0 + h * h);
    vec3 g;
    g.x = a0.x * x0.x + h.x * x0.y;
    g.yz = a0.yz * x12.xz + h.yz * x12.yw;
    return 130.0 * dot(m, g);
}

float smootherstep2(float edge0, float edge1, float x) {
    float t = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0);
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

vec3 oklabToLinear(vec3 c) {
    float l = c.x + 0.3963377774 * c.y + 0.2158037573 * c.z;
    float m = c.x - 0.1055613458 * c.y - 0.0638541728 * c.z;
    float s = c.x - 0.0894841775 * c.y - 1.2914855480 * c.z;
    l = l * l * l;
    m = m * m * m;
    s = s * s * s;
    return vec3(
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s);
}

vec3 toSrgb(vec3 c) {
    c = clamp(c, 0.0, 1.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c));
}

vec3 ramp(float t) {
    float x = clamp(t, 0.0, 1.0) * 2.0;
    float f = x < 1.0 ? x : x - 1.0;
    f = f * f * (3.0 - 2.0 * f);
    vec3 lch = x < 1.0 ? mix(stop0, stop1, f) : mix(stop1, stop2, f);
    lch.x = mix(lch.x, min(lch.x, 0.7), lightMode);
    return toSrgb(oklabToLinear(vec3(lch.x, lch.y * cos(lch.z), lch.y * sin(lch.z))));
}

float hash(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

void main() {
    vec2 frag = qt_TexCoord0 * resolution;
    float y = mix(qt_TexCoord0.y, 1.0 - qt_TexCoord0.y, flip);
    float u = qt_TexCoord0.x;
    float X = (frag.x - resolution.x * 0.5) / max(resolution.y, 1.0);
    float t = time;

    vec3 light = vec3(0.0);
    float cover = 0.0;
    for (int k = 0; k < 3; k++) {
        float layer = float(k);
        if (layer >= layers)
            break;
        float seed = layer * 13.7;
        float pace = t * (1.0 - layer * 0.18);
        float warp = snoise(vec2(X * 0.45 * waveScale + pace * 0.02 + seed, pace * 0.05 + seed));
        float wave = snoise(vec2(X * 0.75 * waveScale + warp * 0.35 - pace * 0.03 + seed, pace * 0.07 - seed)) * 0.72
            + snoise(vec2(X * 1.6 * waveScale + warp * 0.5 + pace * 0.04 - seed, pace * 0.1 + seed * 0.5)) * 0.28;
        float hem = shaderReach + layer * 0.07 + wave * 0.15 * shaderAmplitude;
        hem = mix(-0.25, hem, reveal);

        float soft = (0.04 + blend * 0.16) * (1.0 + layer * 0.9);
        float rise = hem - y;
        float low = -soft - glow * 0.14;
        float high = 0.26 + soft * 0.6;
        float body = pow(smootherstep2(low, high, rise), 1.5 + glow * 0.6);
        float lobes = 0.86 + 0.14 * snoise(vec2(X * 0.9 * waveScale - pace * 0.025 + seed, y * 0.3 + pace * 0.04));
        float alpha = clamp(body * lobes * (layer < 0.5 ? 1.0 : 0.32 / layer), 0.0, 1.0);

        vec3 tint = ramp(u + 0.05 * sin(pace * 0.08 + layer * 2.3) + layer * 0.1 + max(rise, 0.0) * 0.05);
        light = 1.0 - (1.0 - light) * (1.0 - tint * alpha);
        cover = 1.0 - (1.0 - cover) * (1.0 - alpha);
    }

    float fade = smootherstep2(0.0, 0.7, reveal);
    float strength = clamp(brightness, 0.0, 2.0);
    light *= fade * min(strength, 1.0);
    cover *= fade * min(strength, 1.0);
    light = 1.0 - pow(1.0 - light, vec3(max(strength, 1.0)));
    float dither = (hash(frag) - 0.5) / 255.0;

    if (lightMode > 0.5) {
        vec3 tint = cover > 0.0001 ? light / cover : vec3(0.0);
        cover *= smootherstep2(0.0, 0.25, cover);
        float alpha = cover * 0.7;
        fragColor = vec4(tint * alpha + dither, clamp(alpha + dither, 0.0, 1.0)) * qt_Opacity;
        return;
    }
    fragColor = vec4(light + dither, clamp(cover + dither, 0.0, 1.0)) * qt_Opacity;
}
