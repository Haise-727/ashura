#version 440
// Ashura edge visualizer: visdunes. Fed by modules/ashura/edgeVisualizer/VisualizerSurface.qml.
// Build: qsb --glsl "300 es,330" --hlsl 50 --msl 12 -o visdunes.frag.qsb visdunes.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;       // seconds, scaled by the motion setting
    float layers;     // ripple: 2..7 layers; threads: 2 * layers + 2 strings
    float dots;       // 1: halftone dots
    float flash;      // 1: white flash on beats
    float travel;     // dunes: 1 = travel from the middle, 0 = spectrum
    float histPhase;  // 0..1: how far into the 0.1 s step the history is
    float beat;       // 0..1, jumps on a beat and fades (CavaFeed.beatPulse)
    vec2 res;         // the item's size in pixels
    vec4 c0; vec4 c1; vec4 c2; vec4 c3; vec4 c4;   // the palette
    vec4 h0; vec4 h1; vec4 h2; vec4 h3; vec4 h4; vec4 h5; vec4 h6; vec4 h7; vec4 h8; vec4 h9; vec4 h10; vec4 h11; vec4 h12; vec4 h13; vec4 h14; vec4 h15;   // history, newest first: bass, mid, high, drop
    vec4 s0; vec4 s1; vec4 s2; vec4 s3; vec4 s4; vec4 s5; vec4 s6; vec4 s7; vec4 s8; vec4 s9; vec4 s10; vec4 s11; vec4 s12;   // spectrum, bass first (50 used)
} ubuf;

const float TAU = 6.2831853;
const float PI = 3.1415927;

// The levels the middle played `age` seconds ago (h0 is now, each next one 0.1 s older)
vec4 histAt(float age) {
    vec4 H[16] = vec4[16](ubuf.h0, ubuf.h1, ubuf.h2, ubuf.h3, ubuf.h4, ubuf.h5, ubuf.h6, ubuf.h7, ubuf.h8, ubuf.h9, ubuf.h10, ubuf.h11, ubuf.h12, ubuf.h13, ubuf.h14, ubuf.h15);
    float k = max(age, 0.0) / 0.1;
    float p = clamp(ubuf.histPhase, 0.0, 1.0);
    if (k < p) return mix(H[0], H[1], p > 0.001 ? k / p : 1.0);
    float j = min(k - p + 1.0, 14.999);
    int i = int(floor(j));
    return mix(H[i], H[i + 1], fract(j));
}
// z: 0 = bass .. 1 = highs
float lvl(float age, float z) {
    vec4 v = histAt(age);
    return v.x * (1.0 - z) * (1.0 - z) + v.y * 2.0 * z * (1.0 - z) + v.z * z * z;
}
// u: 0 = bass .. 1 = highs, from cava's 50 bars
float specAt(float u) {
    float S[52] = float[52](ubuf.s0.x, ubuf.s0.y, ubuf.s0.z, ubuf.s0.w, ubuf.s1.x, ubuf.s1.y, ubuf.s1.z, ubuf.s1.w, ubuf.s2.x, ubuf.s2.y, ubuf.s2.z, ubuf.s2.w, ubuf.s3.x, ubuf.s3.y, ubuf.s3.z, ubuf.s3.w, ubuf.s4.x, ubuf.s4.y, ubuf.s4.z, ubuf.s4.w, ubuf.s5.x, ubuf.s5.y, ubuf.s5.z, ubuf.s5.w, ubuf.s6.x, ubuf.s6.y, ubuf.s6.z, ubuf.s6.w, ubuf.s7.x, ubuf.s7.y, ubuf.s7.z, ubuf.s7.w, ubuf.s8.x, ubuf.s8.y, ubuf.s8.z, ubuf.s8.w, ubuf.s9.x, ubuf.s9.y, ubuf.s9.z, ubuf.s9.w, ubuf.s10.x, ubuf.s10.y, ubuf.s10.z, ubuf.s10.w, ubuf.s11.x, ubuf.s11.y, ubuf.s11.z, ubuf.s11.w, ubuf.s12.x, ubuf.s12.y, ubuf.s12.z, ubuf.s12.w);
    float f = clamp(u, 0.0, 1.0) * 49.0;
    int i = int(floor(f));
    return mix(S[i], S[min(i + 1, 49)], fract(f));
}
vec3 palI(int i) {
    i = i - (i / 5) * 5;
    return i == 0 ? ubuf.c0.rgb : i == 1 ? ubuf.c1.rgb : i == 2 ? ubuf.c2.rgb : i == 3 ? ubuf.c3.rgb : ubuf.c4.rgb;
}
// premultiplied "over"
vec4 over(vec4 dst, vec3 c, float a) { return vec4(c * a, a) + dst * (1.0 - a); }
float edgeEnv(float x) { return pow(sin(PI * clamp(x, 0.0, 1.0)), 0.45); }
// a soft white flash from the bottom middle on beats (off unless switched on)
vec4 addFlash(vec4 acc, vec2 px) {
    if (ubuf.flash < 0.5) return acc;
    vec2 g = vec2(px.x - ubuf.res.x * 0.5, px.y) / (ubuf.res.x * 0.3);
    return over(acc, vec3(1.0), 0.5 * ubuf.beat * exp(-dot(g, g) * 1.5));
}

// The music drawn in dots: big at the bottom, shrinking up the dune, coloured
// from the middle out. Travel: the dune rolls out from the middle; spectrum:
// each column is a pitch, bass in the middle.
void main() {
    vec2 px = vec2(qt_TexCoord0.x * ubuf.res.x, (1.0 - qt_TexCoord0.y) * ubuf.res.y);
    float W = ubuf.res.x, H = ubuf.res.y, s = 11.0;
    float row = floor(px.y / s);
    float xoff = (row - floor(row / 2.0) * 2.0) * s * 0.5;
    float ci = floor((px.x - xoff) / s);
    vec2 cc = vec2((ci + 0.5) * s + xoff, (row + 0.5) * s);
    float u = min(1.0, abs(cc.x / W - 0.5) * 2.0);
    float lev = ubuf.travel > 0.5 ? lvl(u * 1.4, u * 0.8) * (1.0 - 0.3 * u) : specAt(u);
    float h = H * 0.95 * lev * edgeEnv(cc.x / W);
    vec4 acc = vec4(0.0);
    if (cc.y < h + s * 0.5) {
        float dd = clamp(cc.y / max(h, 1.0), 0.0, 1.0);
        float r = s * 0.48 * (1.0 - dd * 0.75);
        float dist = length(px - cc);
        float body = smoothstep(r + 0.7, r - 0.7, dist);
        float ring = clamp(smoothstep(r + 1.6, r + 0.6, dist) - body, 0.0, 1.0);
        acc = over(acc, vec3(0.04, 0.03, 0.06), 0.55 * ring);
        vec3 col = mix(palI(int(min(4.0, floor(u * 5.0)))), vec3(1.0), 0.25 + dd * 0.45);
        acc = over(acc, col, body * (1.0 - dd * 0.3));
    }
    fragColor = addFlash(acc, px) * ubuf.qt_Opacity;
}
