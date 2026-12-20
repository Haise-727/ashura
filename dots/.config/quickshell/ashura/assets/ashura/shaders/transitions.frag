// Ashura: the transition pack. Nine ways to change a wallpaper, chosen by `fx`.
// The idea and most of the names follow gl-transitions (MIT, github.com/gl-transitions);
// each is written out again here for the wallpaper layer's inputs. Compiled to
// transitions.vN.frag.qsb: Qt caches shaders by file name, so bump N on every change
// or a running shell keeps the old one.
//
// Every effect gives exactly the old picture at t = 0 and exactly the new one at
// t = 1, so the hand-over with the real background cannot show. Extra work
// (warps, glows) is scaled by sin(pi t) or built so it vanishes at both ends.
//
//   0 iris       the new picture opens from a point
//   1 crosswarp  both pictures stretch through each other
//   2 glitch     rows of colour channels slip apart
//   3 ripple     a ring spreads out, bending what it crosses
//   4 squares    random squares flip over
//   5 shatter    cells of a broken pane flip at random times
//   6 dots       round dots grow outwards from the middle
//   7 push       the new picture pushes the old one off
//   8 dust       the old picture crumbles into grains and blows away; the new one
//                gathers out of grains, the character first (when its cut-out map
//                is there: fieldTex), then the world around it
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

// qt_Matrix + qt_Opacity first (Qt's vertex shader demands it), then floats only,
// then the vec4s: a vec2 among the floats breaks the std140 layout.
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;          // 0..1, linear in time
    float fx;         // which effect
    float sw;         // screen, px
    float sh;
    float seed;       // a different one every change
    float hasMask;    // 1: fieldTex holds the new picture's character map (dust)
    vec4 cropOld;     // image uv = xy + screen uv * zw (cover, centred, as the background draws it)
    vec4 cropNew;
    vec4 ember;       // the new palette's most vivid colour
    vec4 ink;         // its lightest tone
};
layout(binding = 1) uniform sampler2D oldTex;
layout(binding = 2) uniform sampler2D newTex;
layout(binding = 3) uniform sampler2D fieldTex;   // character map in the new picture's space: B < 0.5 inside

const float PI = 3.14159265;

vec3 A(vec2 uv) { return texture(oldTex, cropOld.xy + clamp(uv, 0.0, 1.0) * cropOld.zw).rgb; }
vec3 B(vec2 uv) { return texture(newTex, cropNew.xy + clamp(uv, 0.0, 1.0) * cropNew.zw).rgb; }

float hash11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
float hash21(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
vec2 hash22(vec2 p) { return vec2(hash21(p), hash21(p + 71.7)); }
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 4; i++) { v += a * noise(p); p = p * 2.03 + 11.7; a *= 0.5; }
    return v / 0.9375;
}

vec3 iris(vec2 uv, float p, float ar, float s) {
    vec2 c = vec2(0.5) + (vec2(hash11(s * 91.0), hash11(s * 37.0 + 5.0)) - 0.5) * 0.5;
    float d = length((uv - c) * vec2(ar, 1.0));
    float maxd = length(vec2(max(c.x, 1.0 - c.x) * ar, max(c.y, 1.0 - c.y)));
    float w = 0.07;
    float r = p * (maxd + 2.0 * w) - w;
    float v = 1.0 - smoothstep(r - w, r + w, d);
    // the new picture settles in as it opens
    return mix(A(uv), B(c + (uv - c) * (0.88 + 0.12 * v)), v);
}

vec3 crosswarp(vec2 uv, float p, float ar, float s) {
    float x = smoothstep(0.0, 1.0, p * 2.0 + uv.x - 1.0);
    return mix(A((uv - 0.5) * (1.0 - x) + 0.5), B((uv - 0.5) * x + 0.5), x);
}

vec3 glitch(vec2 uv, float p, float ar, float s) {
    float k = sin(PI * p);
    vec2 block = floor(uv * vec2(1.0, 38.0));
    float tick = floor(p * 18.0 + s * 50.0);
    float n = hash21(block + tick * 13.7);
    float on = step(0.62, n) * k;
    float shift = (hash21(block + tick * 3.1) - 0.5) * 0.18 * on;
    vec2 r = uv + vec2(shift * 1.0, 0.0);
    vec2 g = uv + vec2(shift * 0.6, 0.0);
    vec2 b = uv + vec2(shift * 0.2, 0.0);
    float v = smoothstep(0.35, 0.65, p);
    return vec3(mix(A(r).r, B(r).r, v), mix(A(g).g, B(g).g, v), mix(A(b).b, B(b).b, v));
}

vec3 ripple(vec2 uv, float p, float ar, float s) {
    vec2 c = vec2(0.5) + (vec2(hash11(s * 17.0), hash11(s * 59.0 + 2.0)) - 0.5) * 0.4;
    vec2 dv = (uv - c) * vec2(ar, 1.0);
    float len = length(dv);
    float maxd = length(vec2(max(c.x, 1.0 - c.x) * ar, max(c.y, 1.0 - c.y)));
    float w = 0.10;
    float r = p * (maxd + 2.0 * w) - w;
    float v = 1.0 - smoothstep(r - w, r + w, len);
    vec2 dir = dv / max(len, 1e-4);
    vec2 off = dir * sin(len * 60.0 - p * 34.0) * 0.022 * sin(PI * p);
    off.x /= ar;
    return mix(A(uv + off), B(uv + off), v);
}

vec3 squares(vec2 uv, float p, float ar, float s) {
    vec2 cells = vec2(sw, sh) / 84.0;
    vec2 id = floor(uv * cells);
    float r = hash21(id + s * 100.0);
    float w = 0.22;
    float v = smoothstep(r * (1.0 - w), r * (1.0 - w) + w, p);
    return mix(A(uv), B(uv), v);
}

vec3 shatter(vec2 uv, float p, float ar, float s) {
    vec2 q = uv * vec2(ar, 1.0) * 7.0;
    vec2 cell = floor(q), f = fract(q);
    float d1 = 9.0, d2 = 9.0;
    vec2 id = cell;
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 o = 0.12 + 0.76 * hash22(cell + g + s * 40.0);
            float d = length(g + o - f);
            if (d < d1) { d2 = d1; d1 = d; id = cell + g; }
            else if (d < d2) { d2 = d; }
        }
    }
    float r = hash21(id + s * 77.0);
    float w = 0.22;
    float v = smoothstep(r * (1.0 - w), r * (1.0 - w) + w, p);
    vec3 c = mix(A(uv), B(uv), v);
    // thin cracks between the cells, only while it happens
    float crack = 1.0 - smoothstep(0.0, 0.05, d2 - d1);
    return c * (1.0 - 0.55 * crack * sin(PI * p));
}

vec3 dots(vec2 uv, float p, float ar, float s) {
    vec2 q = fract(uv * vec2(ar, 1.0) * 16.0) - 0.5;
    float d = length(q);
    float dc = max(length((uv - 0.5) * vec2(ar, 1.0)), 1e-4);
    float r = p * (0.9 / dc + 0.07) - 0.03;
    float v = 1.0 - smoothstep(r - 0.03, r + 0.03, d);
    return mix(A(uv), B(uv), v);
}

vec3 push(vec2 uv, float p, float ar, float s) {
    float k = floor(s * 4.0);
    vec2 d = k < 1.0 ? vec2(1, 0) : (k < 2.0 ? vec2(-1, 0) : (k < 3.0 ? vec2(0, 1) : vec2(0, -1)));
    float e = smoothstep(0.0, 1.0, p);
    vec2 u = uv - d * e;
    if (u.x >= 0.0 && u.x <= 1.0 && u.y >= 0.0 && u.y <= 1.0) return A(u);
    return B(uv - d * (e - 1.0));
}


// ---------------------------------------------------------------- dust
// Each picture is a grid of grains (GRAIN px). A grain has its own moment to go (the
// old picture) or to arrive (the new one), and its own speed; between those moments
// it flies along the wind with some swirl. A fragment cannot look up "which grain is
// over me", so it asks the other way round: for each stage of the flight (and each
// speed) where the grain would have to START to land here now, and keeps the one that
// really is at that stage. Grains are 5 px, the flight is 12 stages x 3 speeds.
const float GRAIN = 5.0;
const int NQ = 12;
const int NM = 3;

float dustWave(vec2 uv, vec2 wind) { return clamp(dot(uv - 0.5, wind) * 0.8 + 0.5, 0.0, 1.0); }

// where along its flight (0..1) the grain is, for the old / the new picture
float dustQOld(vec2 cell, vec2 wind, float s) {
    vec2 uv = (cell + 0.5) * GRAIN / vec2(sw, sh);
    float d = 0.30 * dustWave(uv, -wind) + 0.12 * hash21(cell + s * 50.0);
    return clamp((t - d) / 0.50, 0.0, 1.0);
}
float dustQNew(vec2 cell, vec2 wind, float s) {
    vec2 uv = (cell + 0.5) * GRAIN / vec2(sw, sh);
    float h = hash21(cell + s * 90.0 + 13.0);
    float inside = 0.0;
    if (hasMask > 0.5) {
        vec2 iuv = cropNew.xy + uv * cropNew.zw;
        inside = step(texture(fieldTex, iuv).b, 0.5);
    }
    // the character first, then the world outwards from it
    float d = mix(0.42 + 0.22 * dustWave(uv, wind) + 0.05 * h, 0.20 + 0.10 * h, inside);
    return clamp((t - d) / 0.28, 0.0, 1.0);
}
float dustClass(vec2 cell, float s) { return floor(hash21(cell + s * 31.0 + 5.0) * float(NM)); }

// how far a grain of speed class m has flown at stage q (px)
vec2 dustFly(float q, float m, vec2 wind, vec2 p, float s) {
    float sp = 0.7 + 0.6 * m / float(NM - 1);
    vec2 side = vec2(-wind.y, wind.x);
    float sw1 = sin(p.y * 0.011 + s * 40.0) + sin(p.x * 0.007 - s * 20.0);
    return wind * q * q * 0.26 * sw * sp + side * sw1 * 22.0 * q;
}

vec3 dust(vec2 uv, float p, float ar, float s) {
    float flip = s < 0.5 ? 1.0 : -1.0;
    vec2 wind = normalize(vec2(flip, -0.40 - 0.25 * fract(s * 7.0)));
    vec2 P = uv * vec2(sw, sh);
    vec3 voidc = mix(vec3(0.015), ember.rgb, 0.10);
    vec3 col = voidc;

    // the new picture, gathering (stage runs 0 to 1: it comes in from downwind)
    float hit = 0.0;
    vec3 nc = vec3(0.0);
    for (int k = 1; k < NQ && hit < 0.5; k++) {
        float q = float(k) / float(NQ - 1);
        for (int mi = 0; mi < NM; mi++) {
            vec2 D = -dustFly(1.0 - q, float(mi), wind, P, s);
            vec2 src = P - D;
            vec2 cell = floor(src / GRAIN);
            if (dustClass(cell, s) != float(mi)) continue;
            float qc = dustQNew(cell, wind, s);
            if (qc <= 0.0 || abs(qc - q) > 0.5 / float(NQ - 1) + 1e-4) continue;
            nc = B(src / vec2(sw, sh));
            hit = 1.0;
            // a grain thickens as it comes in; at the end it is the picture itself
            nc = mix(voidc, nc, smoothstep(0.0, 0.30, qc));
            break;
        }
    }
    col = mix(col, nc, hit);
    if (t >= 0.999) return B(uv);

    // the old picture, leaving (the grain that has flown least is on top)
    for (int k = 0; k < NQ; k++) {
        float q = float(k) / float(NQ - 1);
        bool got = false;
        for (int mi = 0; mi < NM; mi++) {
            vec2 D = dustFly(q, float(mi), wind, P, s);
            vec2 src = P - D;
            vec2 cell = floor(src / GRAIN);
            if (dustClass(cell, s) != float(mi)) continue;
            float qc = dustQOld(cell, wind, s);
            if (abs(qc - q) > 0.5 / float(NQ - 1) + 1e-4) continue;
            float a = 1.0 - smoothstep(0.55, 1.0, qc);
            if (a <= 0.0) continue;
            col = mix(col, A(src / vec2(sw, sh)), a);
            got = true;
            break;
        }
        if (got) break;
    }
    return col;
}

void main() {
    vec2 uv = qt_TexCoord0;
    float ar = sw / sh;
    float s = fract(seed * 0.1371);
    int k = int(fx + 0.5);
    vec3 c;
    if (k == 0) c = iris(uv, t, ar, s);
    else if (k == 1) c = crosswarp(uv, t, ar, s);
    else if (k == 2) c = glitch(uv, t, ar, s);
    else if (k == 3) c = ripple(uv, t, ar, s);
    else if (k == 4) c = squares(uv, t, ar, s);
    else if (k == 5) c = shatter(uv, t, ar, s);
    else if (k == 6) c = dots(uv, t, ar, s);
    else if (k == 7) c = push(uv, t, ar, s);
    else c = dust(uv, t, ar, s);
    fragColor = vec4(clamp(c, 0.0, 1.0), 1.0) * qt_Opacity;
}
