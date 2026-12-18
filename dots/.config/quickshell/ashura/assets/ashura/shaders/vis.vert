#version 440
// Ashura edge visualizer: the vertex stage shared by visripple, visdunes and
// visthreads. Qt's own one has no GLSL ES 3 build, so GLES would not link them.
// Build: qsb --glsl "300 es,330" --hlsl 50 --msl 12 -o vis.vert.qsb vis.vert
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;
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
out gl_PerVertex { vec4 gl_Position; };
void main() {
    qt_TexCoord0 = qt_MultiTexCoord0;
    gl_Position = ubuf.qt_Matrix * qt_Vertex;
}
