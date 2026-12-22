#version 440
// The picker's Sandy look: the big picture turns into grains that stream off one side while
// the next one streams in from the other (after skwd-wall v2's Sandy look, MIT,
// github.com/liixini/skwd-wall, redone here as a fragment shader).
//
// A fragment cannot ask "which grain is over me", so it asks, for each step of a grain's
// flight, which grain would have to be at that step to be over it. The flight depends only on
// the step and the grain's strand (its row band), so the inverse is exact enough.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float p;          // 0: only the old picture, 1: only the new one
    float dir;        // +1: grains leave to the left and arrive from the right; -1 the reverse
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
const float STRAND = 34.0;   // px, height of a band that flies together
const int STEPS = 22;

float hash(vec2 c) { return fract(sin(dot(c, vec2(127.1, 311.7)) + seed) * 43758.5453); }

// where a grain of this strand is, from home, at step q of its flight (0 home, 1 gone)
vec2 fly(float q, float strand) {
    float a = hash(vec2(strand, 3.0));
    float reach = hero.z * (0.45 + 0.35 * a);
    return vec2(-dir * reach * q * q,
                sin(q * (4.0 + 3.0 * a) + a * 6.28) * hero.w * 0.09 * q);
}
// when the grain at home starts: the front crosses the picture in the direction of travel
float startOf(vec2 home, bool arriving) {
    float x = clamp((home.x - hero.x) / hero.z, 0.0, 1.0);
    float front = dir > 0.0 ? x : 1.0 - x;
    float n = hash(floor(home / GRAIN));
    return (arriving ? 0.22 : 0.0) + 0.34 * front + 0.08 * n;
}
float flightOf(vec2 home, bool arriving) { return clamp((p - startOf(home, arriving)) / 0.36, 0.0, 1.0); }
bool inHero(vec2 q) { return all(greaterThanEqual(q, hero.xy)) && all(lessThan(q, hero.xy + hero.zw)); }
vec3 pic(sampler2D t, vec4 crop, vec2 home) {
    return texture(t, crop.xy + (home - hero.xy) / hero.zw * crop.zw).rgb;
}

void main() {
    vec2 P = qt_TexCoord0 * vec2(sw, sh);
    vec4 col = vec4(0.0);
    if (inHero(P)) {
        if (flightOf(P, true) >= 1.0) col = vec4(pic(toTex, cropB, P), 1.0);
        else if (flightOf(P, false) <= 0.0) col = vec4(pic(fromTex, cropA, P), 1.0);
    }
    if (p > 0.0 && p < 1.0) {
        // leaving grains first, arriving ones over them
        for (int pass = 0; pass < 2; pass++) {
            bool arriving = pass == 1;
            bool found = false;
            for (int k = 1; k < STEPS && !found; k++) {
                float q = float(k) / float(STEPS);
                for (int d = -1; d <= 1 && !found; d++) {
                    float strand = floor(P.y / STRAND) + float(d);
                    // arriving grains come from behind: the same flight, run backwards and mirrored
                    vec2 off = fly(q, strand) * (arriving ? vec2(-1.0, 1.0) : vec2(1.0));
                    vec2 home = P - off;
                    if (floor(home.y / STRAND) != strand || !inHero(home)) continue;
                    float flown = flightOf(home, arriving);
                    float at = arriving ? 1.0 - flown : flown;
                    if (abs(at - q) > 0.5 / float(STEPS)) continue;
                    // grains thin out the further they are
                    if (hash(floor(home / GRAIN) + 17.0) < q * 0.55) continue;
                    vec2 cell = (floor(home / GRAIN) + 0.5) * GRAIN;
                    vec3 c = arriving ? pic(toTex, cropB, cell) : pic(fromTex, cropA, cell);
                    col = vec4(c * (1.0 + 0.35 * q), 1.0);
                    found = true;
                }
            }
        }
    }
    fragColor = col * qt_Opacity;
}
