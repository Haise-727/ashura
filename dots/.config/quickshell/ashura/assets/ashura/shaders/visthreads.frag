#version 440
// Ashura edge visualizer: visthreads. Fed by modules/ashura/edgeVisualizer/VisualizerSurface.qml.
// Build: qsb --glsl "300 es,330" --hlsl 50 --msl 12 -o visthreads.frag.qsb visthreads.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;       // seconds, faster with the motion setting and with faster songs
    float layers;     // the Detail setting, 2..7: ripple layers, threads 2n+2 strings, dune dot size
    float dots;       // 1: halftone dots
    float flash;      // 1: white flash on beats
    float travel;     // 1: the music rolls out from the middle; 0: a spectrum, bass in the middle
    float histPhase;  // 0..1: how far into the 0.1 s step the history is
    float beat;       // 0..1, jumps on a beat and fades
    float drop;       // 0..1, jumps on a drop and fades slowly
    float travelSec;  // how long the music takes from the middle to an edge
    vec2 res;         // the item's size in pixels
    vec4 c0; vec4 c1; vec4 c2; vec4 c3; vec4 c4;   // the palette
    vec4 h0; vec4 h1; vec4 h2; vec4 h3; vec4 h4; vec4 h5; vec4 h6; vec4 h7; vec4 h8; vec4 h9; vec4 h10; vec4 h11; vec4 h12; vec4 h13; vec4 h14; vec4 h15;   // history, newest first: bass, mid, high, pulse (kick or drop)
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
// u: 0 = bass .. 1 = highs, from the 50 bars
float specAt(float u) {
    float S[52] = float[52](ubuf.s0.x, ubuf.s0.y, ubuf.s0.z, ubuf.s0.w, ubuf.s1.x, ubuf.s1.y, ubuf.s1.z, ubuf.s1.w, ubuf.s2.x, ubuf.s2.y, ubuf.s2.z, ubuf.s2.w, ubuf.s3.x, ubuf.s3.y, ubuf.s3.z, ubuf.s3.w, ubuf.s4.x, ubuf.s4.y, ubuf.s4.z, ubuf.s4.w, ubuf.s5.x, ubuf.s5.y, ubuf.s5.z, ubuf.s5.w, ubuf.s6.x, ubuf.s6.y, ubuf.s6.z, ubuf.s6.w, ubuf.s7.x, ubuf.s7.y, ubuf.s7.z, ubuf.s7.w, ubuf.s8.x, ubuf.s8.y, ubuf.s8.z, ubuf.s8.w, ubuf.s9.x, ubuf.s9.y, ubuf.s9.z, ubuf.s9.w, ubuf.s10.x, ubuf.s10.y, ubuf.s10.z, ubuf.s10.w, ubuf.s11.x, ubuf.s11.y, ubuf.s11.z, ubuf.s11.w, ubuf.s12.x, ubuf.s12.y, ubuf.s12.z, ubuf.s12.w);
    float f = clamp(u, 0.0, 1.0) * 49.0;
    int i = int(floor(f));
    return mix(S[i], S[min(i + 1, 49)], fract(f));
}
// How much music a point at distance d (0 = middle, 1 = edge) shows: what the middle
// played d * travelSec ago, or (spectrum) the pitch at that distance
float levelAt(float d, float z) {
    return ubuf.travel > 0.5 ? lvl(d * ubuf.travelSec, z) * (1.0 - 0.3 * d) : specAt(mix(d, z, 0.35)) * 0.85;
}
float pulseAt(float d) {
    return clamp(histAt(ubuf.travel > 0.5 ? d * ubuf.travelSec : 0.0).w, 0.0, 1.0);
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

// Glowing strings that leave one still point in the middle and fan out towards
// the edges, as if seen at a slant: the near strings (lower) are thick and bright,
// the far ones thin and faint. The music runs out from the middle along them; a
// kick or a drop tightens them (more waves, less swing) instead of making them bigger.
void main() {
    vec2 px = vec2(qt_TexCoord0.x * ubuf.res.x, (1.0 - qt_TexCoord0.y) * ubuf.res.y);
    float H = ubuf.res.y;
    float d = min(1.0, abs(qt_TexCoord0.x - 0.5) * 2.0);
    float pulse = clamp(pulseAt(d) + ubuf.drop * 0.6, 0.0, 1.0);
    float A = H * 0.3 * levelAt(d, 0.35) * (1.0 - 0.45 * pulse) * pow(d, 0.6);
    int N = min(16, 2 * int(ubuf.layers + 0.5) + 2);
    float y0 = H * 0.5;
    vec4 acc = vec4(0.0);
    for (int k = 0; k < 16; k++) {
        if (k >= N) break;
        float fk = float(k);
        float o = N > 1 ? fk / float(N - 1) * 2.0 - 1.0 : 0.0;     // -1 lowest .. 1 highest
        float z = (o + 1.0) * 0.5;                                  // 0 near .. 1 far
        float f = (1.2 + 0.1 * fk) * (1.0 + 1.1 * pulse);
        float fan = o * H * 0.36 * pow(d, 1.15);
        float y = y0 + fan + A * (1.0 - 0.45 * z) * sin(TAU * f * d - ubuf.time * (2.2 + 0.15 * fk) + 0.7 * fk);
        float dist = abs(px.y - y);
        float w = 0.5 + 0.9 * (1.0 - z);
        float a = smoothstep(w + 0.8, w, dist) * (0.4 + 0.5 * (1.0 - z)) + exp(-dist / (2.5 + 2.5 * (1.0 - z))) * 0.35 * (1.0 - 0.5 * z);
        acc = over(acc, mix(palI(k), vec3(1.0), 0.2 + 0.2 * ubuf.drop), clamp(a, 0.0, 1.0));
    }
    // the point they leave from
    vec2 g = (px - vec2(ubuf.res.x * 0.5, y0)) / (3.0 + 2.0 * pulse);
    acc = over(acc, mix(ubuf.c0.rgb, vec3(1.0), 0.5), exp(-dot(g, g)) * 0.8);
    fragColor = addFlash(acc, px) * ubuf.qt_Opacity;
}
