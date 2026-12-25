#version 440
// Ashura edge visualizer: waves that show the music. Three frequency ranges are
// kept over the last second, and every hit starts in the middle and travels out to
// the sides. Flat colour, no glow. Two looks:
//   waves   three filled layers standing on the edge, darker the further back
//   lines   one sine line out of a point in the middle, its last moments stepping
//           back behind it
// Fed by modules/ashura/edgeVisualizer/WaveSurface.qml: `hist` is a one pixel high
// picture of the last moments, newest first, bass / mids / highs in red / green / blue.
// Build: qsb --glsl "300 es,330" --hlsl 50 --msl 12 -o viswaves.frag.qsb viswaves.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;       // seconds
    float chorus;     // 0..1, eased: the waves stand a little taller
    float shift;      // 0..1: how far the newest sample has travelled towards the next
    float lines;      // 1: the line instead of the filled layers
    vec2 res;         // the item's size in pixels
    vec4 c0; vec4 c1; vec4 c2;          // back, middle, front
} ubuf;
layout(binding = 1) uniform sampler2D hist;

const float TAU = 6.2831853;
const float STEPS = 64.0;     // samples in hist
const float REACH = 44.0;     // how many of them lie between the middle and a side

vec3 sampled(float at) { return textureLod(hist, vec2((clamp(at, 0.0, STEPS - 1.0) + 0.5) / STEPS, 0.5), 0.0).rgb; }

// bass, mids and highs as they were when the ripple now at d left the middle
// (softened over a few samples, so a sharp hit bends a line without kinking it)
vec3 music(float d) {
    float at = d * REACH - ubuf.shift;
    return 0.25 * sampled(at - 1.6) + 0.5 * sampled(at) + 0.25 * sampled(at + 1.6);
}

// how far x is from the middle, 0..1
float fromMiddle(float x) { return abs(x - 0.5) * 2.0; }

vec4 over(vec4 dst, vec3 c, float a) { return vec4(c * a, a) + dst * (1.0 - a); }

// a grid of dots; size is the share of a cell's half width the dot fills
float dots(vec2 p, float cell, float size) {
    vec2 q = vec2(p.x + p.y, p.y - p.x) * 0.70710678 / cell;
    vec2 f = fract(q) - 0.5;
    return clamp((size * 0.5 - length(f)) * cell + 0.5, 0.0, 1.0);
}

// how far the pixel is from a curve with value here and next (one pixel on)
float off(float y, float here, float next) {
    float slope = next - here;
    return (y - here) / sqrt(1.0 + slope * slope);
}

float stroke(float dist, float width) { return clamp(width * 0.5 - abs(dist) + 0.5, 0.0, 1.0); }

// a line with a thin edge in the other tone, so a near one passes in front of the
// ones behind it and none is lost against the picture
vec4 line(vec4 acc, float dist, float width, vec3 col, float a) {
    vec3 edge = vec3(step(dot(ubuf.c2.rgb, vec3(0.299, 0.587, 0.114)), 0.45));
    acc = over(acc, edge, 0.5 * a * a * stroke(dist, width + 3.0));
    return over(acc, col, a * stroke(dist, width));
}

// ---- the layers: the crest of one, in pixels above the edge
float crest(float x, vec3 m, int k) {
    float d = fromMiddle(x);
    float level = k == 0 ? m.r : k == 1 ? mix(m.g, m.r, 0.3) : mix(m.b, m.r, 0.35);
    float base = k == 0 ? 0.16 : k == 1 ? 0.11 : 0.06;
    float amp = k == 0 ? 0.62 : k == 1 ? 0.5 : 0.4;
    float cycles = k == 0 ? 1.7 : k == 1 ? 3.1 : 5.3;
    float speed = k == 0 ? 0.3 : k == 1 ? 0.5 : 0.85;
    float env = pow(max(0.0, sin(3.1415927 * clamp(x, 0.0, 1.0))), 0.75);   // low in the corners
    float roll = sin(TAU * (cycles * d - speed * ubuf.time) + float(k) * 2.1);
    float ripple = sin(TAU * (cycles * 2.3 * d - speed * 1.7 * ubuf.time) + float(k));
    float h = base + amp * level * (0.72 + 0.28 * roll) + (0.02 + 0.05 * m.b) * ripple * level + 0.025 * roll;
    return ubuf.res.y * h * env * (1.0 + 0.12 * ubuf.chorus);
}

// ---- the lines
// how tall they stand: the bass most, the mids with it
float loud(vec3 m) { return clamp(m.r * 0.65 + m.g * 0.55, 0.0, 1.0); }

// they leave a point: nothing in the middle, opening out, calmer at the very ends
float spread(float s) { return smoothstep(0.0, 0.24, s) * (1.0 - 0.7 * smoothstep(0.84, 1.0, s)); }

// echo: the line as it was j moments ago, smaller and higher the older it is
float echo(float s, float j) {
    float k = 1.0 - 0.11 * j;
    float far = s / k;
    vec3 m = music(far + 0.13 * j);
    float amp = ubuf.res.y * 0.34 * k * spread(far) * (0.2 + 0.8 * loud(m)) * (1.0 + 0.1 * ubuf.chorus);
    float y = amp * sin(TAU * (3.0 * pow(far, 0.8) - 0.8 * (ubuf.time - 0.12 * j)));
    return y + j * ubuf.res.y * 0.085 * smoothstep(0.0, 0.5, s);
}

// the point everything comes from: a dot that swells with the bass, a thin ring round it
vec4 source(vec4 acc, vec2 at) {
    float bass = music(0.0).r;
    float r = 2.5 + 3.5 * bass;
    float d = length(at);
    acc = over(acc, ubuf.c2.rgb, clamp(r - d + 0.5, 0.0, 1.0));
    return over(acc, ubuf.c2.rgb, 0.45 * stroke(d - (r + 4.0 + 4.0 * bass), 1.2));
}

void main() {
    float x = qt_TexCoord0.x;
    float px = 1.0 / max(1.0, ubuf.res.x);
    float up = (1.0 - qt_TexCoord0.y) * ubuf.res.y;   // pixels above the edge
    vec2 p = qt_TexCoord0 * ubuf.res;
    float s = fromMiddle(x), t = fromMiddle(x + px);
    vec3 m = music(s);
    vec3 n = music(t);
    float fromX = (x - 0.5) * ubuf.res.x;
    vec4 acc = vec4(0.0);

    if (ubuf.lines > 0.5) {
        float y = up - ubuf.res.y * 0.34;
        for (int k = 4; k >= 0; k--) {                        // oldest first
            float j = float(k);
            float d = off(y, echo(s, j), echo(t, j));
            float size = 1.0 - 0.11 * j;
            float a = (k == 0 ? 1.0 : k == 1 ? 0.76 : k == 2 ? 0.58 : k == 3 ? 0.44 : 0.32)
                * (1.0 - smoothstep(0.9, 1.0, s / size));
            vec3 col = mix(ubuf.c2.rgb, ubuf.c0.rgb, j / 4.0);
            acc = line(acc, d, 5.0 * size * size * size, col, a);
        }
        acc = source(acc, vec2(fromX, y));
    } else {                                                  // filled layers
        for (int k = 0; k < 3; k++) {
            float h = crest(x, m, k);
            float above = off(up, h, crest(x + px, n, k));
            vec3 col = k == 0 ? ubuf.c0.rgb : k == 1 ? ubuf.c1.rgb : ubuf.c2.rgb;
            float inside = clamp(0.5 - above, 0.0, 1.0);
            acc = over(acc, col, (k == 0 ? 0.55 : k == 1 ? 0.62 : 0.74) * inside);
            // dots on the back two layers, larger towards the crest
            if (k < 2) {
                float close = clamp(up / max(1.0, h), 0.0, 1.0);
                acc = over(acc, col, (k == 0 ? 0.60 : 0.45) * inside * dots(p + vec2(ubuf.time * (k == 0 ? 3.0 : -5.0), 0.0), 6.5, 0.8 * close * close));
            }
            acc = over(acc, col, stroke(above, 2.4));
        }
    }
    fragColor = acc * ubuf.qt_Opacity;
}
