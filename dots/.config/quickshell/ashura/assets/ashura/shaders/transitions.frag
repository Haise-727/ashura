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
//   9 slats      vertical slats turn over one after another (v2's "spinning slats")
//  10 sketch     the picture's line art is drawn on paper, then the colour fills in
//  11 sand       the old picture becomes grains that swirl out of the middle (a donut);
//                the new one swirls in, the character first
//  12 bloom      a wavy shape shrinks round the old picture, then grows out holding the new one
//  13 cutout     the character steps out with a white frame, the world follows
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

// ---------------------------------------------------------------- slats
vec3 slats(vec2 uv, float p, float ar, float s) {
    const float N = 11.0;
    float i = floor(uv.x * N);
    float cx = (i + 0.5) / N;
    // each slat turns a little after the one before it (from the side the seed picks)
    float order = s < 0.5 ? i / (N - 1.0) : 1.0 - i / (N - 1.0);
    float q = clamp((p - order * 0.32) / 0.68, 0.0, 1.0);
    if (q <= 0.0) return A(uv);        // not turned yet / done: the plain pictures, no gaps
    if (q >= 1.0) return B(uv);
    q = q * q * (3.0 - 2.0 * q);
    float th = 3.14159265 * q;
    float sc = max(abs(cos(th)), 0.015);
    float dx = uv.x - cx;
    float hw = 0.5 / N * 0.94;
    vec3 backdrop = mix(vec3(0.02), ember.rgb, 0.10);
    if (abs(dx) > hw * sc) return backdrop;
    vec2 src = vec2(cx + dx / sc, uv.y);
    vec3 c = th < 1.5707963 ? A(src) : B(src);
    float shade = 1.0 - 0.55 * sin(th) * (0.4 + 0.6 * smoothstep(-hw, hw, dx * (cos(th) > 0.0 ? 1.0 : -1.0)));
    return c * shade;
}

// ---------------------------------------------------------------- sketch
float lumaB(vec2 uv) { return dot(B(uv), vec3(0.299, 0.587, 0.114)); }
float edgeB(vec2 uv) {
    vec2 px = vec2(1.6 / sw, 1.6 / sh);
    float tl = lumaB(uv + vec2(-px.x, -px.y)), t = lumaB(uv + vec2(0.0, -px.y)), tr = lumaB(uv + vec2(px.x, -px.y));
    float l = lumaB(uv + vec2(-px.x, 0.0)), r = lumaB(uv + vec2(px.x, 0.0));
    float bl = lumaB(uv + vec2(-px.x, px.y)), b = lumaB(uv + vec2(0.0, px.y)), br = lumaB(uv + vec2(px.x, px.y));
    float gx = -tl - 2.0 * l - bl + tr + 2.0 * r + br;
    float gy = -tl - 2.0 * t - tr + bl + 2.0 * b + br;
    return length(vec2(gx, gy));
}
float charAt(vec2 uv) {
    if (hasMask < 0.5) return 0.0;
    return step(texture(fieldTex, cropNew.xy + clamp(uv, 0.0, 1.0) * cropNew.zw).b, 0.5);
}

vec3 sketch(vec2 uv, float p, float ar, float s) {
    vec3 paper = mix(vec3(0.93, 0.90, 0.83), ink.rgb, 0.10);
    vec3 pen = mix(vec3(0.30, 0.26, 0.22), ember.rgb, 0.15);
    // the old picture fades to paper
    vec3 col = mix(A(uv), paper, smoothstep(0.0, 0.22, p));
    // lines appear in a wandering order, the character's first
    float ch = charAt(uv);
    float order = mix(0.25 + 0.75 * noise(uv * vec2(ar, 1.0) * 5.0 + s * 20.0), 0.0 + 0.3 * noise(uv * vec2(ar, 1.0) * 9.0), ch);
    float drawP = clamp((p - 0.10) / 0.42, 0.0, 1.0);
    float on = smoothstep(order - 0.02, order + 0.02, drawP * 1.05);
    float e = smoothstep(0.12, 0.34, edgeB(uv));
    col = mix(col, pen, e * on * 0.85);
    // the colour fills in as a blot that spreads out from the character (or the middle)
    vec2 d = (uv - vec2(0.5, 0.5)) * vec2(ar, 1.0);
    float r = length(d) + 0.07 * (noise(uv * vec2(ar, 1.0) * 4.0 + s * 9.0) - 0.5);
    r = mix(r, r * 0.30, ch);
    float maxR = length(vec2(0.5 * ar, 0.5)) * 1.2 + 0.2;
    float fillP = clamp((p - 0.36) / 0.64, 0.0, 1.0);
    fillP = fillP * fillP * (3.0 - 2.0 * fillP);
    float v = 1.0 - smoothstep(fillP * maxR - 0.06, fillP * maxR + 0.02, r);
    if (p <= 0.0) return A(uv);
    if (p >= 1.0) return B(uv);
    return mix(col, B(uv), v);
}

// ---------------------------------------------------------------- sand (swirl)
// Like dust, but every grain turns about the middle while it flies: the old picture
// opens a hole in the middle that widens into a ring of sand, the new one swirls back in.
// A turn about a point is the same for every grain at one stage of the flight, so the
// inverse a fragment needs (where did my grain start?) is exact.
vec2 swirlHome(vec2 P, vec2 C, float ang, float sc) {
    vec2 d = (P - C) / sc;
    float c = cos(-ang), sn = sin(-ang);
    return C + vec2(c * d.x - sn * d.y, sn * d.x + c * d.y);
}
float sandQOld(vec2 cell, vec2 C, float maxR, float s) {
    vec2 pos = (cell + 0.5) * GRAIN;
    float rn = length(pos - C) / maxR;
    float d = 0.34 * rn + 0.10 * hash21(cell + s * 50.0);
    return clamp((t - d) / 0.50, 0.0, 1.0);
}
float sandQNew(vec2 cell, vec2 C, float maxR, float s) {
    vec2 pos = (cell + 0.5) * GRAIN;
    vec2 uv = pos / vec2(sw, sh);
    float rn = length(pos - C) / maxR;
    float h = hash21(cell + s * 90.0 + 13.0);
    float d = 0.42 + 0.24 * rn + 0.05 * h;
    float inside = charAt(uv);
    d = mix(d, 0.22 + 0.12 * rn + 0.05 * h, inside);
    return clamp((t - d) / 0.30, 0.0, 1.0);
}
vec3 sand(vec2 uv, float p, float ar, float s) {
    float dir = s < 0.5 ? 1.0 : -1.0;
    vec2 C = vec2(sw, sh) * 0.5;
    float maxR = length(C);
    vec2 P = uv * vec2(sw, sh);
    vec3 voidc = mix(vec3(0.015), ember.rgb, 0.10);
    vec3 col = voidc;
    float hit = 0.0;
    vec3 nc = vec3(0.0);
    // the new picture, swirling in (from outside, turning back)
    for (int k = 1; k < NQ && hit < 0.5; k++) {
        float q = float(k) / float(NQ - 1);
        for (int mi = 0; mi < NM; mi++) {
            float f = 1.0 - q;
            float ang = dir * (1.6 + 0.9 * float(mi)) * f * f * 2.2;
            float sc = 1.0 + (0.5 + 0.25 * float(mi)) * f;
            vec2 home = swirlHome(P, C, -ang, 1.0 / sc);
            vec2 cell = floor(home / GRAIN);
            if (dustClass(cell, s) != float(mi)) continue;
            float qc = sandQNew(cell, C, maxR, s);
            if (qc <= 0.0 || abs(qc - q) > 0.5 / float(NQ - 1) + 1e-4) continue;
            nc = mix(voidc, B(home / vec2(sw, sh)), smoothstep(0.0, 0.30, qc));
            hit = 1.0;
            break;
        }
    }
    col = mix(col, nc, hit);
    if (p >= 0.999) return B(uv);
    // the old picture, spreading out in a spiral
    for (int k = 0; k < NQ; k++) {
        float q = float(k) / float(NQ - 1);
        bool got = false;
        for (int mi = 0; mi < NM; mi++) {
            float ang = dir * (1.6 + 0.9 * float(mi)) * q * q * 2.2;
            float sc = 1.0 + (0.5 + 0.25 * float(mi)) * q;
            vec2 home = swirlHome(P, C, ang, sc);
            vec2 cell = floor(home / GRAIN);
            if (dustClass(cell, s) != float(mi)) continue;
            float qc = sandQOld(cell, C, maxR, s);
            if (abs(qc - q) > 0.5 / float(NQ - 1) + 1e-4) continue;
            float a = 1.0 - smoothstep(0.55, 1.0, qc);
            if (a <= 0.0) continue;
            col = mix(col, A(home / vec2(sw, sh)), a);
            got = true;
            break;
        }
        if (got) break;
    }
    return col;
}

// ---------------------------------------------------------------- bloom
float bloomR(float ang, float s) {
    return 1.0 + 0.09 * cos(ang * 10.0 + s * 6.28318) + 0.045 * cos(ang * 17.0 - s * 9.0);
}
vec3 bloom(vec2 uv, float p, float ar, float s) {
    vec3 bg = mix(mix(ember.rgb, ink.rgb, 0.65), vec3(0.8), 0.25);
    vec2 d = (uv - 0.5) * vec2(ar, 1.0);
    float ang = atan(d.y, d.x);
    float r = length(d) / bloomR(ang, s);
    float maxR = length(vec2(0.5 * ar, 0.5)) * 1.25;
    float hold = 0.36;
    float rs = mix(maxR, 0.30, smoothstep(0.0, hold, p));
    float rg = mix(0.30, maxR, smoothstep(hold, 1.0, p));
    float R = p < hold ? rs : rg;
    float edge = 1.5 / sh;
    float inside = 1.0 - smoothstep(R - edge, R + edge, r);
    vec3 a = A(uv), b = B(uv);
    vec3 ga = vec3(dot(a, vec3(0.299, 0.587, 0.114))), gb = vec3(dot(b, vec3(0.299, 0.587, 0.114)));
    vec3 pic = p < hold ? mix(a, ga, smoothstep(0.0, hold, p)) : mix(gb, b, smoothstep(hold, 1.0, p));
    if (p <= 0.0) return a;
    if (p >= 1.0) return b;
    return mix(bg, pic, inside);
}

// ---------------------------------------------------------------- cutout
vec3 cutout(vec2 uv, float p, float ar, float s) {
    if (hasMask < 0.5) return bloom(uv, p, ar, s);
    vec2 cc = vec2(0.5, 0.52);
    vec3 a = A(uv);
    vec3 dimA = mix(a, vec3(dot(a, vec3(0.299, 0.587, 0.114))) * 0.55, smoothstep(0.0, 0.28, p));
    float u = smoothstep(0.10, 0.48, p);
    vec2 uvc = cc + (uv - cc) / (0.82 + 0.18 * u);
    vec4 f = texture(fieldTex, cropNew.xy + clamp(uvc, 0.0, 1.0) * cropNew.zw);
    float inC = (1.0 - smoothstep(0.495, 0.505, f.b)) * u;
    vec3 col = mix(dimA, B(uvc), inC);
    // the white frame round the character
    float frame = (1.0 - smoothstep(0.0, 0.02, abs(f.b - 0.5) - 0.03)) * u * (1.0 - smoothstep(0.62, 0.9, p));
    col = mix(col, vec3(1.0), frame * 0.95);
    // then the world follows, outwards from the character
    vec2 d = (uv - cc) * vec2(ar, 1.0);
    float maxR = length(vec2(0.5 * ar, 0.5)) * 1.2 + 0.1;
    float rw = clamp((p - 0.46) / 0.54, 0.0, 1.0);
    rw = rw * rw * (3.0 - 2.0 * rw) * maxR;
    float v = 1.0 - smoothstep(rw - 0.08, rw + 0.02, length(d));
    if (p <= 0.0) return a;
    if (p >= 1.0) return B(uv);
    return mix(col, B(uv), v);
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
    else if (k == 8) c = dust(uv, t, ar, s);
    else if (k == 9) c = slats(uv, t, ar, s);
    else if (k == 10) c = sketch(uv, t, ar, s);
    else if (k == 11) c = sand(uv, t, ar, s);
    else if (k == 12) c = bloom(uv, t, ar, s);
    else c = cutout(uv, t, ar, s);
    fragColor = vec4(clamp(c, 0.0, 1.0), 1.0) * qt_Opacity;
}
