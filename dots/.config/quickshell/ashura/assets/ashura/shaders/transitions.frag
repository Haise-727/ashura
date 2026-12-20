// Ashura: the transition pack. Sixteen ways to change a wallpaper, chosen by `fx`.
// The idea and most of the names follow gl-transitions (MIT, github.com/gl-transitions);
// each is written out again here for the wallpaper layer's inputs. Compiled to
// transitions.vN.frag.qsb: Qt caches shaders by file name, so bump N on every change
// or a running shell keeps the old one.
//
// Every effect gives exactly the old picture at t = 0 and exactly the new one at
// t = 1, so the hand-over with the real background cannot show. Extra work
// (warps, glows) is scaled by sin(pi t) or built so it vanishes at both ends.
//
//   0 wipe       a soft edge sweeps across, at a different angle each time
//   1 iris       the new picture opens from a point
//   2 crosswarp  both pictures stretch through each other
//   3 pixelate   both break into squares and back
//   4 glitch     rows of colour channels slip apart
//   5 ripple     a ring spreads out, bending what it crosses
//   6 squares    random squares flip over
//   7 shatter    cells of a broken pane flip at random times
//   8 dissolve   the new picture eats in through noise, with an ember edge
//   9 smoke      a drifting, warped dissolve
//  10 melt       the new picture runs down from the top in streaks
//  11 zoom       a zoom blur pulls from one picture to the other
//  12 dots       round dots grow outwards from the middle
//  13 push       the new picture pushes the old one off
//  14 flash      an overexposed flash hides the change
//  15 fadecolor  both fade through the palette's colour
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
    vec4 cropOld;     // image uv = xy + screen uv * zw (cover, centred, as the background draws it)
    vec4 cropNew;
    vec4 ember;       // the new palette's most vivid colour
    vec4 ink;         // its lightest tone
};
layout(binding = 1) uniform sampler2D oldTex;
layout(binding = 2) uniform sampler2D newTex;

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

vec3 wipe(vec2 uv, float p, float ar, float s) {
    float a = s * 2.0 * PI;
    vec2 dir = vec2(cos(a), sin(a));
    float q = dot((uv - 0.5) * vec2(ar, 1.0), dir);
    float extent = 0.5 * (abs(dir.x) * ar + abs(dir.y));
    float w = 0.10;
    float m = (p * 2.0 - 1.0) * (extent + w);
    return mix(A(uv), B(uv), smoothstep(-w, w, m - q));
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

vec3 pixelate(vec2 uv, float p, float ar, float s) {
    float d = min(p, 1.0 - p);
    float steps = 50.0;
    float dist = d > 0.0 ? ceil(d * steps) / steps : 0.0;
    vec2 size = 2.0 * dist / vec2(26.0 * ar / 1.7778, 26.0);
    vec2 q = dist > 0.0 ? (floor(uv / size) + 0.5) * size : uv;
    return mix(A(q), B(q), smoothstep(0.35, 0.65, p));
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

vec3 dissolve(vec2 uv, float p, float ar, float s) {
    float n = fbm(uv * vec2(ar, 1.0) * 4.5 + s * 30.0);
    float w = 0.06;
    float pp = p * (1.0 + 2.0 * w) - w;
    float v = smoothstep(n - w, n + w, pp);
    vec3 c = mix(A(uv), B(uv), v);
    float edge = 1.0 - smoothstep(0.0, w * 1.4, abs(n - pp));
    return c + ember.rgb * edge * 0.5 * sin(PI * p);
}

vec3 smoke(vec2 uv, float p, float ar, float s) {
    vec2 q = uv * vec2(ar, 1.0) * 2.4;
    float n = fbm(q + fbm(q * 1.3 + p * 0.8 + s * 20.0) * 1.6);
    float w = 0.2;
    float pp = p * (1.0 + 2.0 * w) - w;
    float v = smoothstep(n - w, n + w, pp);
    return mix(A(uv + vec2(0.0, -0.04 * v)), B(uv), v);
}

vec3 melt(vec2 uv, float p, float ar, float s) {
    float col = 0.6 * noise(vec2(uv.x * 14.0, s * 20.0)) + 0.4 * noise(vec2(uv.x * 46.0, s * 7.0));
    float edge = p * 1.56 - col * 0.5 - 0.04;
    float v = 1.0 - smoothstep(edge - 0.02, edge + 0.02, uv.y);
    float k = 1.0 - 0.4 * sin(PI * p);
    vec3 old = A(vec2(uv.x, edge + (uv.y - edge) * k));
    // the front glows a little, hot where it is thin
    float glow = exp(-abs(uv.y - edge) * 28.0) * sin(PI * p);
    return mix(old, B(uv), v) + ember.rgb * glow * 0.5;
}

vec3 zoom(vec2 uv, float p, float ar, float s) {
    vec2 c = vec2(0.5) + (vec2(hash11(s * 23.0), hash11(s * 71.0)) - 0.5) * 0.2;
    float k = sin(PI * p) * 0.32;
    vec3 a = vec3(0.0), b = vec3(0.0);
    for (int i = 0; i < 12; i++) {
        float f = float(i) / 11.0;
        vec2 u = c + (uv - c) * (1.0 - k * f);
        a += A(u);
        b += B(u);
    }
    return mix(a / 12.0, b / 12.0, smoothstep(0.3, 0.7, p));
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

vec3 flash(vec2 uv, float p, float ar, float s) {
    vec3 c = mix(A(uv), B(uv), smoothstep(0.38, 0.62, p));
    float f = pow(sin(PI * p), 5.0);
    return mix(c, ink.rgb * 1.15, f * 0.85);
}

vec3 fadecolor(vec2 uv, float p, float ar, float s) {
    vec3 mid = mix(ember.rgb, ink.rgb, 0.25) * 0.55;
    vec3 c = mix(A(uv), mid, smoothstep(0.0, 0.5, p));
    return mix(c, B(uv), smoothstep(0.5, 1.0, p));
}

void main() {
    vec2 uv = qt_TexCoord0;
    float ar = sw / sh;
    float s = fract(seed * 0.1371);
    int k = int(fx + 0.5);
    vec3 c;
    if (k == 0) c = wipe(uv, t, ar, s);
    else if (k == 1) c = iris(uv, t, ar, s);
    else if (k == 2) c = crosswarp(uv, t, ar, s);
    else if (k == 3) c = pixelate(uv, t, ar, s);
    else if (k == 4) c = glitch(uv, t, ar, s);
    else if (k == 5) c = ripple(uv, t, ar, s);
    else if (k == 6) c = squares(uv, t, ar, s);
    else if (k == 7) c = shatter(uv, t, ar, s);
    else if (k == 8) c = dissolve(uv, t, ar, s);
    else if (k == 9) c = smoke(uv, t, ar, s);
    else if (k == 10) c = melt(uv, t, ar, s);
    else if (k == 11) c = zoom(uv, t, ar, s);
    else if (k == 12) c = dots(uv, t, ar, s);
    else if (k == 13) c = push(uv, t, ar, s);
    else if (k == 14) c = flash(uv, t, ar, s);
    else c = fadecolor(uv, t, ar, s);
    fragColor = vec4(clamp(c, 0.0, 1.0), 1.0) * qt_Opacity;
}
