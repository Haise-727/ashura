#version 440
// The picker's Sandy look: the big picture comes apart into dust that drifts off the next one,
// which is there underneath from the start (after skwd-wall v2's Sandy look, MIT,
// github.com/liixini/skwd-wall, redone here as a fragment shader).
//
// A fragment cannot ask "which grain is over me", so it asks, for each step of a grain's
// flight, which grain would have to be at that step to be over it. The flight depends only on
// the step and on which of a few headings the grain has, so the inverse is exact enough.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float p;          // 0: only the old picture, 1: only the new one
    float dir;        // +1: the dust leaves to the left, starting at the left edge; -1 the reverse
    float seed;
    float sw;         // this item, px
    float sh;
    vec4 hero;        // the picture's place in this item, px: x, y, w, h
    vec4 cropA;       // picture uv = xy + hero uv * zw
    vec4 cropB;
};
layout(binding = 1) uniform sampler2D fromTex;
layout(binding = 2) uniform sampler2D toTex;

const float GRAIN = 3.0;     // px
const int STEPS = 20;
const int WAYS = 4;          // headings a grain can have
const float LIFE = 0.42;     // of the whole change, how long one grain drifts

// (no sine: with large coordinates it loses precision and draws streaks)
float hash(vec2 c) {
    vec3 q = fract(vec3(c.x, c.y, c.x) * 0.1031 + seed * 0.013);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
// where a grain with this heading is, from home, at q of its drift (0 home, 1 gone)
vec2 drift(float q, int way) {
    float a = float(way) / float(WAYS - 1);                     // 0..1
    vec2 to = vec2(-dir * (0.05 + 0.07 * a), -0.10 + 0.07 * a);
    return to * hero.z * q * q;
}
int wayOf(vec2 cell) { return int(min(floor(hash(cell + 31.0) * float(WAYS)), float(WAYS - 1))); }
// the dust leaves from one side first, ragged
float startOf(vec2 cell) {
    float x = clamp((cell.x * GRAIN - hero.x) / hero.z, 0.0, 1.0);
    float front = dir > 0.0 ? x : 1.0 - x;
    return (1.0 - LIFE - 0.14) * front + 0.14 * hash(cell);
}
float driftOf(vec2 cell) { return clamp((p - startOf(cell)) / LIFE, 0.0, 1.0); }
bool inHero(vec2 q) { return all(greaterThanEqual(q, hero.xy)) && all(lessThan(q, hero.xy + hero.zw)); }
vec3 pic(sampler2D t, vec4 crop, vec2 at) {
    return texture(t, crop.xy + (at - hero.xy) / hero.zw * crop.zw).rgb;
}

void main() {
    vec2 P = qt_TexCoord0 * vec2(sw, sh);
    vec4 col = vec4(0.0);
    if (inHero(P)) {
        // the new picture, except where an old grain has not left yet
        if (p >= 1.0 || driftOf(floor(P / GRAIN)) > 0.0) col = vec4(pic(toTex, cropB, P), 1.0);
        else col = vec4(pic(fromTex, cropA, P), 1.0);
    }
    if (p > 0.0 && p < 1.0) {
        bool found = false;
        for (int k = 1; k < STEPS && !found; k++) {
            float q = float(k) / float(STEPS);
            for (int way = 0; way < WAYS && !found; way++) {
                vec2 home = P - drift(q, way);
                vec2 cell = floor(home / GRAIN);
                if (!inHero(home) || wayOf(cell) != way) continue;
                if (abs(driftOf(cell) - q) > 0.5 / float(STEPS)) continue;
                if (hash(cell + 17.0) < q) continue;                // the dust thins as it goes
                vec3 c = pic(fromTex, cropA, (cell + 0.5) * GRAIN);
                // over the new picture it fades into it; past the edge it just fades (premultiplied)
                col = inHero(P) ? vec4(mix(col.rgb, c, 1.0 - q * q), 1.0) : vec4(c * (1.0 - q), 1.0 - q);
                found = true;
            }
        }
    }
    fragColor = col * qt_Opacity;
}
