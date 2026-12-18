#version 440
// Ashura edge visualizer: visripple. Fed by modules/ashura/edgeVisualizer/VisualizerSurface.qml.
// Build: qsb --glsl "300 es,330" --hlsl 50 --msl 12 -o visripple.frag.qsb visripple.frag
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
// The same, blurred over +-0.2 s: the history is a snapshot every 0.1 s, and sampling it
// as it is leaves a kink at each snapshot, which looks like twitching
float lvlB(float age, float z) {
    return (lvl(age - 0.2, z) + 2.0 * lvl(age - 0.1, z) + 3.0 * lvl(age, z) + 2.0 * lvl(age + 0.1, z) + lvl(age + 0.2, z)) / 9.0;
}
float pulseB(float age) {
    return (histAt(age - 0.2).w + 2.0 * histAt(age - 0.1).w + 3.0 * histAt(age).w + 2.0 * histAt(age + 0.1).w + histAt(age + 0.2).w) / 9.0;
}
// How much music a point at distance d (0 = middle, 1 = edge) shows: what the middle
// played d * travelSec ago, or (spectrum) the pitch at that distance
float levelAt(float d, float z) {
    if (ubuf.travel > 0.5) return lvlB(d * ubuf.travelSec, z) * (1.0 - 0.3 * d);
    float u = mix(d, z, 0.35);
    return (specAt(u - 0.04) + 2.0 * specAt(u) + specAt(u + 0.04)) * 0.25 * 0.85;
}
float pulseAt(float d) {
    return clamp(pulseB(ubuf.travel > 0.5 ? d * ubuf.travelSec : 0.0), 0.0, 1.0);
}
vec3 palI(int i) {
    i = i - (i / 5) * 5;
    return i == 0 ? ubuf.c0.rgb : i == 1 ? ubuf.c1.rgb : i == 2 ? ubuf.c2.rgb : i == 3 ? ubuf.c3.rgb : ubuf.c4.rgb;
}
// premultiplied "over"
vec4 over(vec4 dst, vec3 c, float a) { return vec4(c * a, a) + dst * (1.0 - a); }
float edgeEnv(float x) { return pow(sin(PI * clamp(x, 0.0, 1.0)), 0.45); }
// (the white flash on beats is drawn by the shell, EdgeMusic: a radial glow that is
// not cut off at the strip's edge; the uniform stays so the layout stays)
vec4 addFlash(vec4 acc, vec2 px) { return acc; }
// Layers far (z = 1: high, small, hazy) to near (z = 0: big, sharp). Rolling out,
// each point shows what the middle played a moment ago, so a kick runs out to both
// edges as a surge and the crests run outwards; a drop lifts and brightens it all.
void main() {
    vec2 px = vec2(qt_TexCoord0.x * ubuf.res.x, (1.0 - qt_TexCoord0.y) * ubuf.res.y);
    float H = ubuf.res.y;
    float d = min(1.0, abs(qt_TexCoord0.x - 0.5) * 2.0);
    vec3 haze = vec3(0.063, 0.047, 0.086);
    vec4 acc = vec4(0.0);
    float pulse = pulseAt(d);
    float lift = 1.0 + 0.4 * ubuf.drop;
    int L = int(ubuf.layers + 0.5);
    for (int k = 0; k < 7; k++) {
        if (k >= L) break;
        float z = L > 1 ? 1.0 - float(k) / float(L - 1) : 0.0;
        vec3 col = mix(mix(palI(L - 1 - k), haze, 0.5 * z), vec3(1.0), 0.25 * ubuf.drop * (1.0 - z));
        float base = 0.05 + 0.4 * z, amp = 0.5 - 0.3 * z;
        float cycles = 1.5 + 2.4 * z, om = 2.3 + 1.4 * z;
        float A = levelAt(d, z);
        float c = 0.5 + 0.5 * sin(TAU * cycles * d - om * ubuf.time + float(k) * 1.3);
        float crest = H * (base + amp * A * (0.25 + 0.75 * c) * lift + amp * pulse * 0.3 * (1.0 - 0.6 * z));
        crest *= edgeEnv(qt_TexCoord0.x) * 0.35 + 0.65;
        float soft = 0.8 + 2.2 * z;
        float inside = smoothstep(crest + soft, crest - soft, px.y);
        float grad = mix(0.04, 0.12 + 0.3 * (1.0 - z), clamp(px.y / max(crest, 1.0), 0.0, 1.0));
        acc = over(acc, col, inside * grad);
        if (ubuf.dots > 0.5 && (k - (k / 2) * 2) == 1) {
            float cell = floor(5.0 + 4.0 * (1.0 - z));
            vec2 q = fract(px / cell) - 0.5;
            acc = over(acc, mix(col, vec3(1.0), 0.4), 0.5 * inside * smoothstep(0.26, 0.18, length(q)));
        }
        float dist = abs(px.y - crest);
        float lw = 0.5 + 1.1 * (1.0 - z);
        float line = smoothstep(lw + soft * 0.6, lw, dist) * (0.45 + 0.5 * (1.0 - z) + 0.3 * ubuf.drop);
        float glow = exp(-dist / 5.0) * (0.3 + 0.4 * pulse) * (1.0 - z);
        acc = over(acc, mix(col, vec3(1.0), 0.2), clamp(line + glow, 0.0, 1.0));
    }
    fragColor = addFlash(acc, px) * ubuf.qt_Opacity;
}
