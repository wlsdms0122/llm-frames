export const kind = "canvas";
export const quality = { supersample: 1, blur: 1 };
export const opaque = true;
export const defaults = {
  base: "#F2F4F6",
  colors: ["#DCE8FF", "#FFE3EC", "#E3F7EE"],
  speed: 1,
  spread: 0.7,
  grain: 0.035,
  vignette: 0.15,
};

const MOST_COLORS = 5;

const VERTEX = `#version 300 es
void main() {
  vec2 corner = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2));
  gl_Position = vec4(corner * 2.0 - 1.0, 0.0, 1.0);
}`;

// Colours are mixed as their sRGB values.
const FRAGMENT = `#version 300 es
precision highp float;
uniform vec2 resolution;
uniform float aspect;
uniform float tau;
uniform vec3 base;
uniform vec3 colors[${MOST_COLORS}];
uniform int count;
uniform float spread;
uniform float grain;
uniform float vignette;
out vec4 color;

float hash(vec2 p) {
  p = fract(p * vec2(443.897, 441.423));
  p += dot(p, p.yx + 19.19);
  return fract((p.x + p.y) * p.x);
}

void main() {
  vec2 uv = gl_FragCoord.xy / resolution;
  vec2 q = vec2(uv.x * aspect, uv.y);
  vec3 c = base;
  for (int i = 0; i < ${MOST_COLORS}; i++) {
    if (i >= count) break;
    float index = float(i);
    vec2 center = vec2(
      0.5 * aspect + 0.42 * aspect * sin(tau * (0.11 + 0.03 * index) + 2.1 * index),
      0.5 + 0.38 * cos(tau * (0.09 + 0.025 * index) + 1.7 * index));
    float d = length(q - center) / spread;
    c = mix(c, colors[i], (1.0 - smoothstep(0.0, 1.0, d)) * 0.85);
  }
  float v = length(uv - 0.5) * 1.4;
  c *= 1.0 - vignette * v * v;
  c += (hash(gl_FragCoord.xy + fract(tau * 7.0) * 100.0) - 0.5) * grain;
  color = vec4(c, 1.0);
}`;

function compiled(gl, type, source) {
  const shader = gl.createShader(type);
  gl.shaderSource(shader, source);
  gl.compileShader(shader);
  if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(`backdrop shader: ${gl.getShaderInfoLog(shader)}`);
  return shader;
}

// `color` as red, green and blue from 0 to 1, read back from a 2D context, which writes an opaque colour as #rrggbb
// and any other as rgba(...). Alpha is dropped: the backdrop is opaque.
function channels(context, name, color) {
  if (typeof color !== "string" || !CSS.supports("color", color)) throw new Error(`${name}: ${JSON.stringify(color)} is not a colour`);
  context.fillStyle = color;
  const written = context.fillStyle;
  const values = written.startsWith("#")
    ? [1, 3, 5].map((at) => parseInt(written.slice(at, at + 2), 16))
    : written.slice(written.indexOf("(") + 1, -1).split(",").slice(0, 3).map(Number);
  return values.map((value) => value / 255);
}

// An opaque background of pale colour blobs drifting slowly over a base colour, with a fine grain that changes each
// frame so gradients do not band once encoded in 8 bits.
export default async function backdrop({ canvas, w, h, args }) {
  const { base, colors, speed, spread, grain, vignette } = { ...defaults, ...args };
  if (!Array.isArray(colors) || colors.length < 2 || colors.length > MOST_COLORS) {
    throw new Error(`colors: expected a list of 2 to ${MOST_COLORS} colours, found ${JSON.stringify(colors)}`);
  }
  if (!(spread > 0)) throw new Error(`spread: expected a size above 0, found ${spread}`);
  const reader = document.createElement("canvas").getContext("2d");
  const baseColor = channels(reader, "base", base);
  const blobColors = colors.map((color) => channels(reader, "colors", color));

  const gl = canvas.getContext("webgl2", { preserveDrawingBuffer: true, premultipliedAlpha: true, antialias: false });
  if (!gl) throw new Error("WebGL2 is not available, and the backdrop is drawn with it");
  const program = gl.createProgram();
  gl.attachShader(program, compiled(gl, gl.VERTEX_SHADER, VERTEX));
  gl.attachShader(program, compiled(gl, gl.FRAGMENT_SHADER, FRAGMENT));
  gl.linkProgram(program);
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(`backdrop program: ${gl.getProgramInfoLog(program)}`);
  gl.useProgram(program);
  gl.bindVertexArray(gl.createVertexArray());
  gl.viewport(0, 0, canvas.width, canvas.height);

  const at = (name) => gl.getUniformLocation(program, name);
  const filled = Array.from({ length: MOST_COLORS }, (_, index) => blobColors[index % blobColors.length]).flat();
  gl.uniform2f(at("resolution"), canvas.width, canvas.height);
  gl.uniform1f(at("aspect"), w / h);
  gl.uniform3fv(at("base"), baseColor);
  gl.uniform3fv(at("colors"), filled);
  gl.uniform1i(at("count"), blobColors.length);
  gl.uniform1f(at("spread"), spread);
  gl.uniform1f(at("grain"), grain);
  gl.uniform1f(at("vignette"), vignette);
  const tau = at("tau");

  return (time) => {
    gl.uniform1f(tau, time * speed + 3);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  };
}
