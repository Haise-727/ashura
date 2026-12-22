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
//   5 dust       three swipes: 1 the old pixels dust away, 2 the character lands alone on the
//                dark, 3 the background completes (no flying: the front is the movement)
//   6 sketch     the picture's line art is drawn on paper, then the colour fills in
//   7 sand       the picture turns about the middle: a hole opens and widens into a ring, the new
//                picture swirls in (no character)
//   8 cutout     the character steps out with a white frame (the box round it is drawn
//                by the layer, over this); the world follows
//   9 layers     the outline is drawn, then several ways of rendering the picture follow
//                over it, each starting before the last has finished
//  10 title      the wallpaper's name in big letters; the character lands on it; the
//                letters dust away in a swipe and the background grows in as they go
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
    float hasLines;   // 1: lineTex holds the new picture's line art (sketch)
    float dbg;        // the layered outline's debug view (0 = off, 1 to 6 = one layer alone)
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
layout(binding = 5) uniform sampler2D lineTex;    // the new picture's line art (dark on white), when hasLines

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

// ---------------------------------------------------------------- grains
// A grain is one GRAIN px square of a picture. Dust and title use plain swipes (a front that
// crosses the screen once; a grain it reaches shrinks away or grows in, nothing flies). Sand
// turns the whole picture about the middle, one stage of the turn at a time: a fragment cannot
// ask "where is each grain", so it asks which stage's grain would be over it (the turn
// about a point is the same for every grain at one stage, so the inverse is exact).
float GRAIN = 5.0;        // px; smaller on a small stage (the Settings preview), set in main
const int NQ = 14;
const int NM = 3;
float dbgLayer = 0.0;     // the layered outline's debug view: show only layer k (0 = all)

float dustClass(vec2 cell, float s) { return floor(hash21(cell + s * 31.0 + 5.0) * float(NM)); }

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
    vec2 px = vec2(0.9 / sw, 0.9 / sh);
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
    // drawn line art when the model made some, else plain edge detection
    float e = hasLines > 0.5
        ? smoothstep(0.02, 0.40, 1.0 - texture(lineTex, cropNew.xy + clamp(uv, 0.0, 1.0) * cropNew.zw).r)
        : smoothstep(0.10, 0.30, edgeB(uv));
    col = mix(col, pen, e * on * (hasLines > 0.5 ? 0.95 : 0.85));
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


bool onScreen(vec2 uv) { return uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0; }

// ---------------------------------------------------------------- dust and title
// Every stage is a SWIPE that crosses the screen in one direction (left to right or right to
// left), and the grains it reaches also drift a little along that direction as they go (or, for
// grains arriving, come in from behind it). Dust: 1 the old pixels dust away, left to right;
// 2 the character builds, right to left; 3 the background builds, left to right (the side it
// starts from is chosen by the seed, the order of the three directions is fixed). A fragment
// cannot ask "which grain is over me", so it asks, for each stage of a grain's drift (and each
// of three speeds), which grain would have to be at that stage to be over it: the drift is the
// same for every grain at one stage, so the inverse is exact.
vec2 dMove(float q, float m, vec2 dir, float len) {
    float k = 0.75 + 0.25 * m;
    vec2 side = vec2(-dir.y, dir.x);
    return dir * len * q * q * k + side * len * 0.18 * sin(q * 5.0 + m * 2.1) * q;
}
float wdir(vec2 uv, vec2 dir) { return clamp(dot(uv - 0.5, dir) * 0.9 + 0.5, 0.0, 1.0); }
// src 0 the old picture, 1 the new one, 2 the title; grp 0 every grain, 1 the character's, 2 the rest
vec4 gatherDir(vec2 P, bool leave, int src, int grp, vec2 dir, float len, float t0, float spread, float dur) {
    for (int k = leave ? 0 : 1; k < NQ; k++) {
        float q = float(k) / float(NQ - 1);
        for (int mi = 0; mi < NM; mi++) {
            vec2 home = leave ? P - dMove(q, float(mi), dir, len) : P + dMove(1.0 - q, float(mi), dir, len);
            vec2 cell = floor(home / GRAIN);
            if (dustClass(cell, s0) != float(mi)) continue;
            vec2 cuv = (cell + 0.5) * GRAIN / vec2(sw, sh);
            if (!onScreen(cuv)) continue;
            if (grp != 0) {
                float ch = charAt(home / vec2(sw, sh));            // per pixel: the silhouette's edge is not blocky
                if (hasMask > 0.5 && ((grp == 1 && ch < 0.5) || (grp == 2 && ch > 0.5))) continue;
                if (hasMask < 0.5 && grp == 1) continue;
            }
            float n = hash21(cell + s0 * 50.0);
            float qc = clamp((t - (t0 + spread * wdir(cuv, dir) + 0.03 * n)) / dur, 0.0, 1.0);
            if (abs(qc - q) > 0.5 / float(NQ - 1) + 1e-4) continue;
            if (!leave && qc <= 0.0) continue;
            vec2 huv = home / vec2(sw, sh);
            float a = leave ? 1.0 - smoothstep(0.5, 1.0, qc) : smoothstep(0.0, 0.14, qc);
            if (src == 0) { if (a > 0.0) return vec4(A(huv), a); continue; }
            if (src == 1) return vec4(B(huv), a);
            vec4 tx = texture(titleTex, huv);
            if (tx.a < 0.04) continue;
            return vec4(tx.rgb / tx.a, a * tx.a);
        }
    }
    return vec4(0.0);
}
vec3 over(vec3 col, vec4 l) { return mix(col, l.rgb, l.a); }

vec3 dust(vec2 uv) {
    if (t >= 0.999) return B(uv);
    vec2 P = uv * vec2(sw, sh);
    vec2 d1 = vec2(s0 < 0.5 ? 1.0 : -1.0, 0.0), d2 = -d1;
    float L = 0.10 * sw;
    vec3 col = voidColour();
    if (hasMask > 0.5) {
        col = over(col, gatherDir(P, false, 1, 2, d1, L, 0.64, 0.22, 0.12));     // 3 the background, left to right
        col = over(col, gatherDir(P, false, 1, 1, d2, L, 0.38, 0.20, 0.12));     // 2 the character, right to left
    } else {
        col = over(col, gatherDir(P, false, 1, 0, d2, L, 0.40, 0.46, 0.12));
    }
    return over(col, gatherDir(P, true, 0, 0, d1, L, 0.0, 0.26, 0.12));           // 1 the old pixels, left to right
}

// Title (after skwd-wall's): the old picture dusts away; the name and the character build
// together in one swipe; the name disintegrates into grains that blow off; and only then does
// the background build, in a swipe of its own.
vec3 title(vec2 uv) {
    if (t >= 0.999) return B(uv);
    vec2 P = uv * vec2(sw, sh);
    vec2 d1 = vec2(s0 < 0.5 ? 1.0 : -1.0, 0.0), d2 = -d1;
    float L = 0.10 * sw;
    vec3 col = voidColour();
    col = over(col, gatherDir(P, false, 1, 2, d1, L, 0.66, 0.22, 0.10));               // the background builds last
    if (hasMask > 0.5) col = over(col, gatherDir(P, false, 1, 1, d2, L, 0.16, 0.12, 0.10)); // with the character
    col = over(col, t < 0.5 ? gatherDir(P, false, 2, 0, d2, L, 0.16, 0.12, 0.10)       // the name builds, on top of it
                            : gatherDir(P, true, 2, 0, d1, L * 1.3, 0.50, 0.14, 0.12));  // and disintegrates
    return over(col, gatherDir(P, true, 0, 0, d1, L, 0.0, 0.12, 0.10));                // the old picture goes first
}

// ---------------------------------------------------------------- sand (swirl)
// the picture, grain by grain, turns about the middle and spreads: a hole opens in the centre and
// widens to a ring; the new picture swirls back in. No character, no flight path.
vec2 sandTurn(float q, float m) { return vec2((s0 < 0.5 ? 1.0 : -1.0) * (1.5 + 0.8 * m) * q * q * 2.0, 1.0 + (0.45 + 0.22 * m) * q); }
float sandQOld(vec2 cell) {
    vec2 pos = (cell + 0.5) * GRAIN;
    float rn = length(pos - 0.5 * vec2(sw, sh)) / length(0.5 * vec2(sw, sh));
    return clamp((t - (0.28 * rn + 0.08 * hash21(cell + s0 * 50.0))) / 0.34, 0.0, 1.0);
}
float sandQNew(vec2 cell) {
    vec2 pos = (cell + 0.5) * GRAIN;
    float rn = length(pos - 0.5 * vec2(sw, sh)) / length(0.5 * vec2(sw, sh));
    return clamp((t - (0.34 + 0.26 * rn + 0.04 * hash21(cell + s0 * 90.0 + 13.0))) / 0.34, 0.0, 1.0);
}
vec2 sandHomeOld(vec2 P, float q, float m) {
    vec2 C = 0.5 * vec2(sw, sh), tr = sandTurn(q, m);
    vec2 d = (P - C) / tr.y;
    float c = cos(-tr.x), sn = sin(-tr.x);
    return C + vec2(c * d.x - sn * d.y, sn * d.x + c * d.y);
}
vec2 sandHomeNew(vec2 P, float q, float m) {
    vec2 C = 0.5 * vec2(sw, sh), tr = sandTurn(1.0 - q, m);
    vec2 d = (P - C) * tr.y;
    float c = cos(tr.x), sn = sin(tr.x);
    return C + vec2(c * d.x - sn * d.y, sn * d.x + c * d.y);
}
vec3 sand(vec2 uv) {
    vec2 P = uv * vec2(sw, sh);
    if (t >= 0.999) return B(uv);
    vec3 col = voidColour();
    for (int k = 1; k < NQ; k++) {
        float q = float(k) / float(NQ - 1);
        bool got = false;
        for (int mi = 0; mi < NM; mi++) {
            vec2 home = sandHomeNew(P, q, float(mi));
            vec2 cell = floor(home / GRAIN);
            if (dustClass(cell, s0) != float(mi)) continue;
            float qc = sandQNew(cell);
            if (qc <= 0.0 || abs(qc - q) > 0.5 / float(NQ - 1) + 1e-4) continue;
            vec2 huv = home / vec2(sw, sh);
            if (!onScreen(huv)) continue;
            col = mix(col, B(huv), smoothstep(0.0, 0.30, qc));
            got = true; break;
        }
        if (got) break;
    }
    for (int k = 0; k < NQ; k++) {
        float q = float(k) / float(NQ - 1);
        bool got = false;
        for (int mi = 0; mi < NM; mi++) {
            vec2 home = sandHomeOld(P, q, float(mi));
            vec2 cell = floor(home / GRAIN);
            if (dustClass(cell, s0) != float(mi)) continue;
            float qc = sandQOld(cell);
            if (abs(qc - q) > 0.5 / float(NQ - 1) + 1e-4) continue;
            vec2 huv = home / vec2(sw, sh);
            if (!onScreen(huv)) continue;
            float a = 1.0 - smoothstep(0.55, 1.0, qc);
            if (a <= 0.0) continue;
            col = mix(col, A(huv), a);
            got = true; break;
        }
        if (got) break;
    }
    return col;
}

// ---------------------------------------------------------------- cutout (the shader half)
vec3 cutout(vec2 uv, float p, float ar, float s) {
    vec2 cc = boxCentre();
    vec3 a = A(uv);
    vec3 dimA = mix(a, vec3(luma(a)) * 0.78, smoothstep(0.0, 0.25, p));
    float u = smoothstep(0.30, 0.60, p);                       // the character steps out
    vec2 uvc = cc + (uv - cc) / (0.90 + 0.10 * u);
    vec4 f = fieldAt(uvc);
    float inC = hasMask > 0.5 ? (1.0 - smoothstep(0.47, 0.53, f.b)) * u : 0.0;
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
// After skwd-wall's drawing change. Everything is drawn from one point on the character (its
// head) in five layers, each in a slanted horizontal front spreading sideways from that point:
// first over the character, then, when that is done, over the background, while the next
// layer already starts on the character. A staircase: layer k's background and layer k+1's
// character run together.
//   1 the outline, blue, 2 one flat colour with the outline, 3 line art (black on the character,
//   blue on the background), 4 pastel watercolour, 5 the picture.
// `dbgLayer` (ashuraWallpapers debugLayer N, 1 to 5; 0 = all) shows one layer alone.
vec2 originPoint() {
    if (hasMask > 0.5) return vec2((charBox.x + charBox.z) * 0.5, charBox.y + 0.14 * (charBox.w - charBox.y));
    return vec2(0.5, 0.40);
}
// the reveal of layer k (1 to 5) at this pixel: its character part runs first, and its background
// part starts when the character part is done, which is also when the next layer's character
// part starts. So the layers follow each other down a staircase.
const float LT0 = 0.08, LCH = 0.15, LBG = 0.17;
float layerReveal(float h, float maxH, float ch, float k) {
    float uc = clamp((t - (LT0 + LCH * (k - 1.0))) / LCH, 0.0, 1.0);
    float ub = clamp((t - (LT0 + LCH * k)) / LBG, 0.0, 1.0);
    float u = mix(ub, uc, ch);
    float front = u * (maxH + 0.12);
    return 1.0 - smoothstep(front - 0.04, front + 0.004, h);
}
vec3 layers(vec2 uv, float p, float ar, float s) {
    vec2 o = originPoint();
    vec4 f = fieldAt(uv);
    float ch = charAt(uv);
    float sdv = hasMask > 0.5 ? (f.b - 0.5) * 2.0 : 1.0;
    // the front: distance sideways from the origin, slanted a little like the reference
    float h = abs((uv.x - o.x) * ar + 0.30 * (uv.y - o.y));
    float maxH = ar * max(o.x, 1.0 - o.x) + 0.30 * max(o.y, 1.0 - o.y) + 0.05;
    vec3 a = A(uv), b = B(uv);
    vec3 dark = voidColour();
    vec3 pen = mix(ember.rgb, vec3(0.30, 0.55, 1.0), 0.35);                 // the blue of the pen
    vec3 paper = mix(vec3(0.95, 0.94, 0.92), ink.rgb, 0.06);

    // 0 the old picture goes grey and dark under it all
    vec3 base = mix(a, vec3(luma(a)) * 0.30 + dark * 0.5, smoothstep(0.0, 0.14, p));

    float m1 = layerReveal(h, maxH, ch, 1.0);
    float m2 = layerReveal(h, maxH, ch, 2.0);
    float m3 = layerReveal(h, maxH, ch, 3.0);
    float m4 = layerReveal(h, maxH, ch, 4.0);
    float m5 = layerReveal(h, maxH, ch, 5.0);
    
    // 1 the outline: blue round the character (on both sides of its edge, so the flat layer cannot
    // hide half of it), and the strong lines of the background in blue
    float e = edgeB(uv);
    float outline = (1.0 - smoothstep(0.0, 0.04, abs(sdv) - 0.03)) * hasMask;
    float lnB = smoothstep(0.34, 0.70, e);
    float mc1 = layerReveal(h, maxH, 1.0, 1.0);
    float mc2 = layerReveal(h, maxH, 1.0, 2.0);
    vec3 c1 = mix(base, pen, lnB * 0.8 * (1.0 - ch));
    // 2 one flat colour
    vec3 c2 = paper;
    // 3 line art (black on the character, blue on the background), thin
    float ln = smoothstep(0.10, 0.30, e);
    vec3 c3 = mix(paper, ch > 0.5 ? vec3(0.10, 0.10, 0.12) : pen, ln * 0.90);
    // 4 pastel watercolour: the picture softened towards white, in uneven patches
    float blot = fbm(uv * vec2(ar, 1.0) * 6.0 + s * 13.0);
    vec3 q4 = floor(b * 4.0 + 0.5) / 4.0;
    vec3 c4 = mix(paper, mix(q4, b, 0.35), mix(0.45, 0.80, smoothstep(0.30, 0.70, blot)));
    c4 = mix(c4, vec3(0.08, 0.08, 0.10), ln * (ch > 0.5 ? 0.60 : 0.0));
    c4 = mix(c4, pen, ln * (ch > 0.5 ? 0.0 : 0.40));

    vec3 col;
    float pw = clamp(outline, 0.0, 1.0);
    if (dbgLayer > 0.5) {
        col = dark;
        if (dbgLayer < 1.5) { col = mix(col, c1, m1); col = mix(col, pen, pw * mc1); }
        else if (dbgLayer < 2.5) { col = mix(col, c2, m2); col = mix(col, pen, pw * mc2); }
        else if (dbgLayer < 3.5) col = mix(col, c3, m3);
        else if (dbgLayer < 4.5) col = mix(col, c4, m4);
        else col = mix(col, b, m5);
        return col;
    }
    col = mix(base, c1, m1);
    col = mix(col, c2, m2);
    col = mix(col, pen, pw * mc1 * (1.0 - m3));          // the outline is drawn over the flat layer, until the line art takes over
    col = mix(col, c3, m3);
    col = mix(col, c4, m4);
    if (p <= 0.0) return a;
    if (p >= 1.0) return b;
    return mix(col, b, m5);
}

void main() {
    vec2 uv = qt_TexCoord0;
    float ar = sw / sh;
    float s = fract(seed * 0.1371);
    s0 = s;
    dbgLayer = dbg;
    GRAIN = max(1.5, 5.0 * min(sw, 1920.0) / 1920.0);
    int k = int(fx + 0.5);
    vec3 c;
    if (k == 0) c = crosswarp(uv, t, ar, s);
    else if (k == 1) c = glitch(uv, t, ar, s);
    else if (k == 2) c = ripple(uv, t, ar, s);
    else if (k == 3) c = squares(uv, t, ar, s);
    else if (k == 4) c = shatter(uv, t, ar, s);
    else if (k == 5) c = dust(uv);
    else if (k == 6) c = sketch(uv, t, ar, s);
    else if (k == 7) c = sand(uv);
    else if (k == 8) c = cutout(uv, t, ar, s);
    else if (k == 9) c = layers(uv, t, ar, s);
    else c = title(uv);
    fragColor = vec4(clamp(c, 0.0, 1.0), 1.0) * qt_Opacity;
}
