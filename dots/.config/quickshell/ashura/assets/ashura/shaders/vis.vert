#version 440
// Ashura edge visualizer: the vertex stage of viswaves. Qt's own one has no
// GLSL ES 3 build, so GLES would not link it.
// Build: qsb --glsl "300 es,330" --hlsl 50 --msl 12 -o vis.vert.qsb vis.vert
layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float chorus;
    float shift;
    float lines;
    vec2 res;
    vec4 c0; vec4 c1; vec4 c2;
} ubuf;
out gl_PerVertex { vec4 gl_Position; };
void main() {
    qt_TexCoord0 = qt_MultiTexCoord0;
    gl_Position = ubuf.qt_Matrix * qt_Vertex;
}
