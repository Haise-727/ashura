// Ashura: the transition pack. Eleven ways to change a wallpaper, chosen by `fx`.
// The idea and some of the names follow gl-transitions (MIT, github.com/gl-transitions); the
// grain and sketch ones are after skwd-wall v2's sand and drawing changes (MIT,
// github.com/liixini/skwd-wall), written again here for the wallpaper layer's inputs.
// Compiled to transitions.vN.frag.qsb: Qt caches shaders by file name, so bump N on every
// change or a running shell keeps the old one.
//
// Every effect gives exactly the old picture at t = 0 and exactly the new one at t = 1, so
// the hand-over with the real background cannot show.
//
//   0 crosswarp  both pictures stretch through each other
//   1 glitch     rows of colour channels slip apart
//   2 ripple     a ring spreads out, bending what it crosses
//   3 squares    random squares flip over
//   4 shatter    cells of a broken pane flip at random times
//   5 dust       1: the old pixels blow away as a swarm that loops in a figure of eight;
//                2: the character lands alone on the dark; 3: the background completes
//   6 sketch     the picture's line art is drawn on paper, then the colour fills in
//   7 sand       like dust, but the swarm also turns about the middle: a hole opens and
//                widens into a ring; the character gathers first
//   8 cutout     the character steps out with a white frame (the box round it is drawn
//                by the layer, over this); the world follows
//   9 layers     the outline is drawn, then several ways of rendering the picture follow
//                over it, each starting before the last has finished
//  10 title      the wallpaper's name in big letters; the character lands on it; the
//                letters turn to sand and the sand becomes the background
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
    float hasMask;    // 1: fieldTex holds the new picture's character map, charBox its box
    float hasTitle;   // 1: titleTex holds the title (a transparent picture the size of the screen)
    vec4 cropOld;     // image uv = xy + screen uv * zw (cover, centred, as the background draws it)
    vec4 cropNew;
    vec4 ember;       // the new palette's most vivid colour
    vec4 ink;         // its lightest tone
    vec4 charBox;     // the character's box in screen uv: x0, y0, x1, y1
};
layout(binding = 1) uniform sampler2D oldTex;
layout(binding = 2) uniform sampler2D newTex;
layout(binding = 3) uniform sampler2D fieldTex;   // character map in the new picture's space: B < 0.5 inside
layout(binding = 4) uniform sampler2D titleTex;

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


float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

// ---------------------------------------------------------------- the character
float charAt(vec2 uv) {
    if (hasMask < 0.5) return 0.0;
    return step(texture(fieldTex, cropNew.xy + clamp(uv, 0.0, 1.0) * cropNew.zw).b, 0.5);
}
vec4 fieldAt(vec2 uv) { return texture(fieldTex, cropNew.xy + clamp(uv, 0.0, 1.0) * cropNew.zw); }
vec2 boxCentre() { return hasMask > 0.5 ? (charBox.xy + charBox.zw) * 0.5 : vec2(0.5); }

vec3 voidColour() { return mix(vec3(0.014), ember.rgb, 0.09); }

// ---------------------------------------------------------------- the swarm
// A grain is one GRAIN px square of a picture. Each has its own moment to leave (the old
// picture) or to arrive (the new one) and flies for a while between. It cannot be asked
// "where is each grain?" from a fragment, so a fragment asks the other way round: for every
// stage of the flight (and each of three speeds) where would the grain have to START to
// be over me now, and is there a grain that really is at that stage. 14 stages x 3
// speeds. The path is a figure of eight on its side that drifts across the screen, the
// same for every grain at one stage, so the grains that left at different moments are
// strung out along it: a swarm passing through.
float GRAIN = 5.0;        // px; smaller on a small stage (the Settings preview), set in main
const int NQ = 14;
const int NM = 3;

float dustClass(vec2 cell, float s) { return floor(hash21(cell + s * 31.0 + 5.0) * float(NM)); }

// where a grain of speed class m is at stage u (0..1) of its flight, relative to its start
vec2 swarmPath(float u, float m, float s) {
    float k = 0.85 + 0.15 * m;
    float th = 2.0 * PI * u;
    vec2 loop = vec2(0.19 * sw * sin(th), 0.10 * sh * sin(2.0 * th)) * k;
    float dir = s < 0.5 ? 1.0 : -1.0;
    vec2 drift = vec2(dir * 0.40 * sw, -0.05 * sh) * u * u * (0.9 + 0.2 * m);
    return loop + drift;
}
float dustWave(vec2 uv, float s) { return clamp(dot(uv - 0.5, vec2(s < 0.5 ? -1.0 : 1.0, 0.0)) * 0.9 + 0.5, 0.0, 1.0); }

// a layer of grains that LEAVES: colour source `which` 0 old picture, 1 title
// returns rgb and coverage; q(cell) says how far each grain is along its flight
float s0;   // this change's seed, set in main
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


// the moments (as fractions of the whole change) each effect gives its grains; `mode` is
// 0 dust, 1 sand, 2 title; `group` picks, for the title, the character (1) or the rest (2)
float qOldOf(vec2 cell, int mode, int source) {
    vec2 pos = (cell + 0.5) * GRAIN;
    vec2 uv = pos / vec2(sw, sh);
    float h = hash21(cell + s0 * 50.0);
    float d, dur;
    if (mode == 0) { d = 0.16 * dustWave(uv, s0) + 0.05 * h; dur = 0.22; }
    else if (mode == 1) { d = 0.30 * length(pos - 0.5 * vec2(sw, sh)) / length(0.5 * vec2(sw, sh)) + 0.08 * h; dur = 0.26; }
    else if (source == 0) { d = 0.05 * dustWave(uv, s0) + 0.03 * h; dur = 0.14; }       // the old picture goes at once
    else { d = 0.50 + 0.10 * dustWave(uv, 1.0 - s0) + 0.12 * h; dur = 0.26; }             // the letters, later
    return clamp((t - d) / dur, 0.0, 1.0);
}
float qNewOf(vec2 cell, int mode, int group) {
    vec2 pos = (cell + 0.5) * GRAIN;
    vec2 uv = pos / vec2(sw, sh);
    float h = hash21(cell + s0 * 90.0 + 13.0);
    float ch = charAt(uv);
    float wv = dustWave(uv, 1.0 - s0);
    float rn = length(pos - 0.5 * vec2(sw, sh)) / length(0.5 * vec2(sw, sh));
    float d, dur = 0.22;
    if (mode == 0) {
        float db = hasMask > 0.5 ? 0.55 + 0.13 * wv : 0.42 + 0.28 * wv;
        d = mix(db + 0.04 * h, 0.36 + 0.06 * h, ch);
    } else if (mode == 1) {
        float db = hasMask > 0.5 ? 0.46 + 0.28 * rn : 0.38 + 0.36 * rn;
        d = mix(db + 0.03 * h, 0.30 + 0.10 * rn + 0.04 * h, ch);
    } else {
        // title: the character lands at once, the background follows as the letters go
        if (group == 1) { d = 0.32 + 0.04 * h; dur = 0.16; }
        else { d = 0.52 + 0.16 * wv + 0.03 * h; dur = 0.26; }
        if (group == 1 && ch < 0.5) return 0.0;
        if (group == 2 && ch > 0.5) return 0.0;
    }
    return clamp((t - d) / dur, 0.0, 1.0);
}

// forward: a grain's place at stage q is M(home); these are the inverses a fragment needs
vec2 sandTurn(float q, float m) { return vec2((s0 < 0.5 ? 1.0 : -1.0) * (1.5 + 0.8 * m) * q * q * 2.0, 1.0 + (0.45 + 0.22 * m) * q); }
vec2 homeOld(vec2 P, float q, float m, int mode) {
    vec2 L = swarmPath(q, m, s0);
    if (mode != 1) return P - L;
    vec2 C = 0.5 * vec2(sw, sh), tr = sandTurn(q, m);
    vec2 d = (P - 0.55 * L - C) / tr.y;
    float c = cos(-tr.x), sn = sin(-tr.x);
    return C + vec2(c * d.x - sn * d.y, sn * d.x + c * d.y);
}
vec2 homeNew(vec2 P, float q, float m, int mode) {
    float f = 1.0 - q;
    vec2 L = swarmPath(f, m, s0);
    if (mode != 1) return P + L;
    vec2 C = 0.5 * vec2(sw, sh), tr = sandTurn(f, m);
    vec2 d = (P + 0.55 * L - C) * tr.y;
    float c = cos(tr.x), sn = sin(tr.x);
    return C + vec2(c * d.x - sn * d.y, sn * d.x + c * d.y);
}
bool onScreen(vec2 uv) { return uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0; }

// the grains of the old picture (source 0) or of the title (source 1) that are over P
vec4 grainsOld(vec2 P, int mode, int source) {
    for (int k = 0; k < NQ; k++) {
        float q = float(k) / float(NQ - 1);
        for (int mi = 0; mi < NM; mi++) {
            vec2 home = homeOld(P, q, float(mi), mode);
            vec2 cell = floor(home / GRAIN);
            if (dustClass(cell, s0) != float(mi)) continue;
            float qc = qOldOf(cell, mode, source);
            if (abs(qc - q) > 0.5 / float(NQ - 1) + 1e-4) continue;
            vec2 huv = home / vec2(sw, sh);
            if (!onScreen(huv)) continue;
            float a = 1.0 - smoothstep(0.55, 1.0, qc);
            if (source == 0) { if (a > 0.0) return vec4(A(huv), a); continue; }
            vec4 tt = texture(titleTex, huv);
            if (tt.a < 0.04) continue;
            float appear = smoothstep(0.04, 0.22, t);
            return vec4(tt.rgb / tt.a, a * tt.a * appear);
        }
    }
    return vec4(0.0);
}
// the grains of the new picture over P (group 0 all, 1 the character, 2 the rest)
vec4 grainsNew(vec2 P, int mode, int group) {
    for (int k = 1; k < NQ; k++) {
        float q = float(k) / float(NQ - 1);
        for (int mi = 0; mi < NM; mi++) {
            vec2 home = homeNew(P, q, float(mi), mode);
            vec2 cell = floor(home / GRAIN);
            if (dustClass(cell, s0) != float(mi)) continue;
            float qc = qNewOf(cell, mode, group);
            if (qc <= 0.0 || abs(qc - q) > 0.5 / float(NQ - 1) + 1e-4) continue;
            vec2 huv = home / vec2(sw, sh);
            if (!onScreen(huv)) continue;
            return vec4(B(huv), smoothstep(0.0, 0.30, qc));
        }
    }
    return vec4(0.0);
}

vec3 grains(vec2 uv, int mode) {
    vec2 P = uv * vec2(sw, sh);
    if (t >= 0.999) return B(uv);
    vec3 col = voidColour();
    if (mode == 2) {
        // 1 the letters stand on the dark, 2 the character lands on them, 3 the letters go to sand
        // and the sand is the background; the old picture is gone before the letters are read
        vec4 tx = grainsOld(P, 2, 1);
        col = mix(col, tx.rgb, tx.a);
        vec4 bg = grainsNew(P, 2, 2);
        col = mix(col, bg.rgb, bg.a);
        vec4 ch = grainsNew(P, 2, 1);
        col = mix(col, ch.rgb, ch.a);
        vec4 old = grainsOld(P, 2, 0);
        return mix(col, old.rgb, old.a);
    }
    vec4 n = grainsNew(P, mode, 0);
    col = mix(col, n.rgb, n.a);
    vec4 o = grainsOld(P, mode, 0);
    return mix(col, o.rgb, o.a);
}

// ---------------------------------------------------------------- cutout (the shader half)
vec3 cutout(vec2 uv, float p, float ar, float s) {
    vec2 cc = boxCentre();
    vec3 a = A(uv);
    vec3 dimA = mix(a, vec3(luma(a)) * 0.78, smoothstep(0.0, 0.25, p));
    float u = smoothstep(0.30, 0.60, p);                       // the character steps out
    vec2 uvc = cc + (uv - cc) / (0.90 + 0.10 * u);
    vec4 f = fieldAt(uvc);
    float inC = hasMask > 0.5 ? (1.0 - smoothstep(0.495, 0.505, f.b)) * u : 0.0;
    vec3 col = mix(dimA, B(uvc), inC);
    // a frame round it, and a soft shadow outside the frame
    float band = hasMask > 0.5 ? 1.0 - smoothstep(0.0, 0.02, abs(f.b - 0.5) - 0.035) : 0.0;
    float shadow = hasMask > 0.5 ? (1.0 - smoothstep(0.52, 0.95, f.b)) * (1.0 - inC) : 0.0;
    col *= 1.0 - 0.35 * shadow * u;
    col = mix(col, vec3(1.0), band * u * (1.0 - smoothstep(0.62, 0.86, p)) * 0.96);
    // then the world follows, out from the character
    float maxR = length(vec2(max(cc.x, 1.0 - cc.x) * ar, max(cc.y, 1.0 - cc.y))) + 0.1;
    float rw = clamp((p - 0.52) / 0.46, 0.0, 1.0);
    rw = rw * rw * (3.0 - 2.0 * rw) * maxR;
    float v = 1.0 - smoothstep(rw - 0.08, rw + 0.012, length((uv - cc) * vec2(ar, 1.0)));
    if (p <= 0.0) return a;
    if (p >= 1.0) return B(uv);
    return mix(col, B(uv), v);
}

// ---------------------------------------------------------------- layered outline
vec3 halftone(vec2 uv) {
    float C = max(2.0, 7.0 * min(sw, 1920.0) / 1920.0);
    mat2 R = mat2(0.70710678, -0.70710678, 0.70710678, 0.70710678);
    mat2 Rt = mat2(0.70710678, 0.70710678, -0.70710678, 0.70710678);
    vec2 g = R * (uv * vec2(sw, sh)) / C;
    vec2 id = floor(g), f = fract(g) - 0.5;
    vec2 cuv = (Rt * ((id + 0.5) * C)) / vec2(sw, sh);
    vec3 c = B(cuv);
    float rad = sqrt(luma(c)) * 0.66 + 0.05;
    vec3 ground = mix(vec3(0.04), ink.rgb, 0.08);
    return mix(ground, c * 1.15, 1.0 - smoothstep(rad - 0.06, rad + 0.06, length(f)));
}
vec3 layers(vec2 uv, float p, float ar, float s) {
    vec2 cc = boxCentre();
    vec4 f = fieldAt(uv);
    float ch = charAt(uv);
    float sdv = hasMask > 0.5 ? (f.b - 0.5) * 2.0 : 1.0;          // + outside, - inside (only near the edge)
    float depth = hasMask > 0.5 ? f.g : 1.0;                       // 0 on the outline, 1 deep inside
    float rr = length((uv - cc) * vec2(ar, 1.0));
    float maxR = length(vec2(max(cc.x, 1.0 - cc.x) * ar, max(cc.y, 1.0 - cc.y))) + 0.12;
    float wob = 0.05 * (noise(uv * vec2(ar, 1.0) * 3.5 + s * 17.0) - 0.5);
    float r = rr + wob;
    vec3 a = A(uv);
    // 0 the old picture sinks into the dark
    vec3 col = mix(a, vec3(luma(a)) * 0.30 + voidColour() * 0.5, smoothstep(0.0, 0.20, p));
    // 1 the outline: a pen goes round the character
    float ang = atan((uv.y - cc.y), (uv.x - cc.x) * ar) / (2.0 * PI) + 0.5;
    float pen = smoothstep(0.02, 0.32, p) * 1.04;
    float line = (1.0 - smoothstep(0.0, 0.05, abs(sdv) - 0.04)) * step(ang, pen) * hasMask;
    // 2 flat tone inside the character, filling in from the outline
    float fillIn = smoothstep(0.12, 0.46, p) * 1.04;
    vec3 flatTone = floor(B(uv) * 3.0 + 0.5) / 3.0;
    col = mix(col, flatTone, ch * step(depth, fillIn));
    col = mix(col, ink.rgb, line * 0.95 * (1.0 - smoothstep(0.55, 0.8, p)));
    // 3 line art on paper, spreading out from the character
    vec3 paper = mix(vec3(0.93, 0.90, 0.83), ink.rgb, 0.10);
    float e = smoothstep(0.12, 0.34, edgeB(uv));
    vec3 art = mix(paper, mix(vec3(0.25, 0.22, 0.2), ember.rgb, 0.25), e * 0.9);
    float r3 = smoothstep(0.26, 0.64, p) * (maxR + 0.1);
    col = mix(col, art, 1.0 - smoothstep(r3 - 0.07, r3 + 0.01, r));
    // 4 halftone dots in the colours of the picture
    float r4 = smoothstep(0.42, 0.80, p) * (maxR + 0.1);
    col = mix(col, halftone(uv), 1.0 - smoothstep(r4 - 0.07, r4 + 0.01, r));
    // 5 the picture itself
    float r5 = smoothstep(0.62, 1.0, p) * (maxR + 0.12);
    float v5 = 1.0 - smoothstep(r5 - 0.08, r5 + 0.012, r);
    if (p <= 0.0) return a;
    if (p >= 1.0) return B(uv);
    return mix(col, B(uv), v5);
}

void main() {
    vec2 uv = qt_TexCoord0;
    float ar = sw / sh;
    float s = fract(seed * 0.1371);
    s0 = s;
    GRAIN = max(1.5, 5.0 * min(sw, 1920.0) / 1920.0);
    int k = int(fx + 0.5);
    vec3 c;
    if (k == 0) c = crosswarp(uv, t, ar, s);
    else if (k == 1) c = glitch(uv, t, ar, s);
    else if (k == 2) c = ripple(uv, t, ar, s);
    else if (k == 3) c = squares(uv, t, ar, s);
    else if (k == 4) c = shatter(uv, t, ar, s);
    else if (k == 5) c = grains(uv, 0);
    else if (k == 6) c = sketch(uv, t, ar, s);
    else if (k == 7) c = grains(uv, 1);
    else if (k == 8) c = cutout(uv, t, ar, s);
    else if (k == 9) c = layers(uv, t, ar, s);
    else c = grains(uv, 2);
    fragColor = vec4(clamp(c, 0.0, 1.0), 1.0) * qt_Opacity;
}
