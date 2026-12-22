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
//   9 layers     the outline and a crosshair on the head, then coloured line art, black line art, watercolour and
//                the picture, one over the other, each starting before the last has finished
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
    float dbg;        // the layered outline's debug view (0 = off, 1 to 5 = one layer alone)
    float hasWash;    // 1: washTex holds the new picture as watercolour (layered outline)
    float hasStroke;  // 1: strokeTex holds the outline's pen order (layered outline)
    float mapPx;      // screen px in one pixel of the character map
    vec4 cropOld;     // image uv = xy + screen uv * zw (cover, centred, as the background draws it)
    vec4 cropNew;
    vec4 ember;       // the new palette's most vivid colour
    vec4 ink;         // its lightest tone
    vec4 charBox;     // the character's box in screen uv: x0, y0, x1, y1
    vec4 head;        // where the marks go, screen uv: cx, cy, w, h; z = 0 for an unused one,
                      // h below 0 for an eye that gets a painted X instead of a crosshair
    vec4 head2;
    vec4 head3;
    vec4 head4;
    vec4 lineTint;    // the colour of the first line art, taken from the new picture
};
layout(binding = 1) uniform sampler2D oldTex;
layout(binding = 2) uniform sampler2D newTex;
layout(binding = 3) uniform sampler2D fieldTex;   // character map in the new picture's space: B < 0.5 inside
layout(binding = 4) uniform sampler2D titleTex;
layout(binding = 5) uniform sampler2D lineTex;    // the new picture's line art (dark on white), when hasLines
layout(binding = 6) uniform sampler2D washTex;    // the new picture as watercolour, when hasWash
layout(binding = 7) uniform sampler2D strokeTex;  // R: how far along the outline, when hasStroke
layout(binding = 8) uniform sampler2D xTex;       // brush-x.png: three takes of a painted X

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
// After skwd-wall's drawing change. First the new character's outline is drawn over the old
// picture, and a crosshair round its head (each only when there is one). Then four layers wipe over it, each drawn first over the character and then,
// as a slanted band spreading both ways from its head, over the background. A layer does not
// wait for the one before to finish its background: as soon as it has the character, the next
// one starts there, so several bands travel at once. The bands slow down as they finish.
//   1 the outline, with a crosshair round each head or a painted X on the eyes of a close-up, 2 coloured line art on pale paper, 3 black line art on cream,
//   4 watercolour, 5 the picture.
// `dbgLayer` (ashuraWallpapers debugLayer N, 1 to 5; 0 = all) shows one layer alone.
vec2 originPoint() {
    if (hasMask > 0.5) return vec2((charBox.x + charBox.z) * 0.5, charBox.y + 0.14 * (charBox.w - charBox.y));
    return vec2(0.5, 0.40);
}
const float LCH = 0.13;
float LT0 = 0.03, LBG = 0.42;      // the line art waits for layer 1, when there is one (set in layers)
// distance sideways from the origin, slanted a little
float bandAt(vec2 uv, vec2 o, float ar) { return abs((uv.x - o.x) * ar + 0.32 * (uv.y - o.y)); }
float charStart(float k) { return LT0 + LCH * (k - 1.0); }
// how much of layer k (1 to 4) has arrived at this pixel
float layerReveal(float h, float maxBg, float maxCh, float ch, float k) {
    float uc = clamp((t - charStart(k)) / LCH, 0.0, 1.0);
    float ub = clamp((t - charStart(k) - LCH) / LBG, 0.0, 1.0);
    uc = uc * uc * (3.0 - 2.0 * uc);
    ub = 1.0 - pow(1.0 - ub, 2.6);                       // quick out, then settles
    float front = ub * (maxBg + 0.02);
    // characters go first. The box holds only the main ones: whoever stands outside it is
    // reached by the background's band, never left unpainted
    if (ch > 0.5) front = max(front, uc * (maxCh + 0.02));
    return 1.0 - smoothstep(front - 0.006, front + 0.002, h);
}
// how dark the new picture's line is here (0 = bare paper)
float lineAt(vec2 uv) {
    if (hasLines > 0.5)
        return smoothstep(0.06, 0.50, 1.0 - texture(lineTex, cropNew.xy + clamp(uv, 0.0, 1.0) * cropNew.zw).r);
    return smoothstep(0.16, 0.45, edgeB(uv));
}
// Layer 1's pen: thin lines, `d` px from the middle of a line
float inkAt(float d) { float k = max(sh / 1080.0, 0.6); return 1.0 - smoothstep(0.7 * k, 1.7 * k, d); }
// a ring round the head, a line down from its top to the foot of the screen and a short one
// across; `grow` 0..1 draws them
float crosshair(vec4 at, vec2 uv, float ar, float grow, float foot) {
    if (at.z <= 0.0 || at.w <= 0.0 || grow <= 0.0) return 0.0;
    vec2 d = (uv - at.xy) * vec2(ar, 1.0) * sh;                    // px from its middle
    float r = max(at.z * ar, at.w) * sh * 0.60;
    float down = inkAt(abs(d.x)) * step(-r, d.y) * step(d.y, -r + grow * mix(2.25 * r, sh + r, foot));
    float across = inkAt(abs(d.y)) * step(abs(d.x), grow * r * 1.25);
    float ring = inkAt(abs(length(d) - r)) * step(fract(atan(d.x, -d.y) / (2.0 * PI)), grow);
    return max(max(down, across), ring) * 0.85;
}
// a dry-brush X slapped on an eye, redrawn about eight times a second from three takes.
// `n` sets the eyes apart: one lands a moment after the other, mirrored and a take ahead
float brushX(vec4 at, vec2 uv, float ar, float n) {
    if (at.z <= 0.0 || at.w >= 0.0) return 0.0;
    float other = mod(n, 2.0);
    float since = t - (0.02 + 0.045 * other);
    if (since <= 0.0) return 0.0;
    float side = max(at.z * ar, -at.w) * sh * 0.62 * 200.0 / 66.0;   // the take's board, px
    side *= 1.0 + 0.35 * (1.0 - smoothstep(0.0, 0.045, since));       // lands from a little large
    vec2 q = (uv - at.xy) * vec2(ar, 1.0) * sh / side;
    if (other > 0.5) q.x = -q.x;
    q += 0.5;
    if (q.x <= 0.0 || q.x >= 1.0 || q.y <= 0.0 || q.y >= 1.0) return 0.0;
    float takeNo = mod(floor(t * 32.0) + n, 3.0);
    return texture(xTex, vec2((q.x + takeNo) / 3.0, q.y)).r;
}
// the new character's outline, drawn by two pens from its top (the map's `line` says where along
// the outline each pixel is; 0 where there is no line to draw)
float outlineStroke(vec2 uv, float grow) {
    if (hasStroke < 0.5 || hasMask < 0.5 || grow <= 0.0) return 0.0;
    float along = texture(strokeTex, cropNew.xy + clamp(uv, 0.0, 1.0) * cropNew.zw).r;
    if (along < 0.5 / 255.0 || along > grow * 1.02) return 0.0;
    // four taps round the pixel even out the cut-out's steps
    vec2 o = vec2(0.8 * mapPx) / vec2(sw, sh);
    float sd = (fieldAt(uv + o).b + fieldAt(uv - o).b + fieldAt(uv + vec2(o.x, -o.y)).b
                + fieldAt(uv + vec2(-o.x, o.y)).b) * 0.25 - 0.5;
    // the map holds +-16 of its pixels, and climbs twice as fast across the edge itself
    return inkAt(abs(sd) * 32.0 * mapPx * 0.6);
}
vec3 layers(vec2 uv, float p, float ar, float s) {
    vec3 a = A(uv), b = B(uv);
    if (p <= 0.0) return a;
    if (p >= 1.0) return b;
    if (head.z > 0.0 || (hasMask > 0.5 && hasStroke > 0.5)) { LT0 = 0.17; LBG = 0.31; }
    if (min(min(head.w, head2.w), min(head3.w, head4.w)) < 0.0) { LT0 = 0.22; LBG = 0.26; }   // the X gets its moment
    vec2 o = originPoint();
    float ch = charAt(uv);
    float sdv = hasMask > 0.5 ? (fieldAt(uv).b - 0.5) * 2.0 : 1.0;
    float h = bandAt(uv, o, ar);
    float maxBg = max(max(bandAt(vec2(0.0), o, ar), bandAt(vec2(1.0, 0.0), o, ar)),
                      max(bandAt(vec2(0.0, 1.0), o, ar), bandAt(vec2(1.0), o, ar)));
    float maxCh = max(max(bandAt(charBox.xy, o, ar), bandAt(charBox.zy, o, ar)),
                      max(bandAt(charBox.xw, o, ar), bandAt(charBox.zw, o, ar)));

    float line = lineAt(uv);
    float edge = hasMask > 0.5 ? 0.6 * (1.0 - smoothstep(0.0, 0.10, abs(sdv))) : 0.0;   // round the character, soft
    float shade = 1.0 - luma(b);

    // 1 line art in the picture's colour on paper faintly tinted with it, more where it is dark
    vec3 tint = lineTint.rgb;
    vec3 c1 = mix(mix(vec3(0.95), tint, 0.04), mix(vec3(1.0), tint, 0.30), shade * (0.20 + 0.25 * ch));
    c1 = mix(c1, tint, max(line, edge));
    // 2 black line art on cream
    vec3 black = vec3(0.09, 0.09, 0.11);
    vec3 c2 = mix(vec3(0.965, 0.950, 0.915), black, max(line * 0.95, edge));
    // 3 watercolour with the lines over it
    vec3 wash;
    if (hasWash > 0.5) wash = texture(washTex, cropNew.xy + clamp(uv, 0.0, 1.0) * cropNew.zw).rgb;
    else wash = mix(vec3(0.95, 0.94, 0.91), floor(b * 5.0 + 0.5) / 5.0, 0.7);
    vec3 c3 = mix(wash, black, max(line * 0.80, edge * 0.8));

    float m1 = layerReveal(h, maxBg, maxCh, ch, 1.0);
    float m2 = layerReveal(h, maxBg, maxCh, ch, 2.0);
    float m3 = layerReveal(h, maxBg, maxCh, ch, 3.0);
    float m4 = layerReveal(h, maxBg, maxCh, ch, 4.0);

    float grow = smoothstep(0.0, 0.14, t);
    float first = max(outlineStroke(uv, grow), crosshair(head, uv, ar, grow, 1.0));
    first = max(first, max(crosshair(head2, uv, ar, grow, 0.0),
                    max(crosshair(head3, uv, ar, grow, 0.0), crosshair(head4, uv, ar, grow, 0.0))));
    first = max(first, max(max(brushX(head, uv, ar, 0.0), brushX(head2, uv, ar, 1.0)),
                           max(brushX(head3, uv, ar, 2.0), brushX(head4, uv, ar, 3.0))));
    if (dbgLayer > 0.5) {
        vec3 none = voidColour();
        if (dbgLayer < 1.5) return mix(none, tint, first);
        if (dbgLayer < 2.5) return mix(none, c1, m1);
        if (dbgLayer < 3.5) return mix(none, c2, m2);
        if (dbgLayer < 4.5) return mix(none, c3, m3);
        return mix(none, b, m4);
    }
    // layer 1 is drawn on the old picture as it is, and the line art wipes it away
    vec3 col = mix(a, tint, first);
    col = mix(col, c1, m1);
    col = mix(col, c2, m2);
    col = mix(col, c3, m3);
    return mix(col, b, m4);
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
