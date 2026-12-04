const VERTEX = `#version 300 es
void main() {
  vec2 corner = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2));
  gl_Position = vec4(corner * 2.0 - 1.0, 0.0, 1.0);
}`;

// Adds the box-filtered `scale` x `scale` texels under each output pixel, times `weight`. The source's first row is
// the picture's top and the output's is its bottom.
const ADD = `#version 300 es
precision highp float;
precision highp int;
uniform sampler2D source;
uniform int scale;
uniform int height;
uniform float weight;
out vec4 color;
void main() {
  ivec2 pixel = ivec2(gl_FragCoord.xy);
  int row = height - 1 - pixel.y;
  vec4 sum = vec4(0.0);
  for (int j = 0; j < scale; j++) {
    for (int i = 0; i < scale; i++) {
      sum += texelFetch(source, ivec2(pixel.x * scale + i, row * scale + j), 0);
    }
  }
  color = sum * weight;
}`;

const RESOLVE = `#version 300 es
precision highp float;
uniform sampler2D sum;
out vec4 color;
void main() {
  vec4 value = texelFetch(sum, ivec2(gl_FragCoord.xy), 0);
  float alpha = clamp(value.a, 0.0, 1.0);
  color = vec4(clamp(value.rgb, 0.0, alpha), alpha);
}`;

// Averages premultiplied samples in half floats and reduces each by its supersample scale: a frame is `begin`,
// `add` for each sample, then `finish`, whose canvas holds the frame.
export class Accumulator {
  constructor(width, height, scale) {
    this.width = width;
    this.height = height;
    this.scale = scale;
    this.canvas = document.createElement("canvas");
    this.canvas.width = width;
    this.canvas.height = height;
    const gl = this.canvas.getContext("webgl2", {
      alpha: true,
      premultipliedAlpha: true,
      preserveDrawingBuffer: true,
      antialias: false,
    });
    if (!gl) throw new Error("WebGL2 is not available, and samples are averaged with it");
    const largest = gl.getParameter(gl.MAX_TEXTURE_SIZE);
    if (Math.max(width, height) * scale > largest) {
      throw new Error(`the picture ${width} x ${height} at supersample ${scale} is wider than the GPU draws, ${largest} pixels`);
    }
    if (!gl.getExtension("EXT_color_buffer_float")) {
      throw new Error("EXT_color_buffer_float is not available, and samples are summed in half floats");
    }
    this.gl = gl;
    this.addProgram = program(gl, ADD);
    this.resolveProgram = program(gl, RESOLVE);
    this.sum = texture(gl);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA16F, width, height, 0, gl.RGBA, gl.HALF_FLOAT, null);
    this.framebuffer = gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.framebuffer);
    gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, this.sum, 0);
    this.source = texture(gl);
    gl.viewport(0, 0, width, height);
  }

  begin() {
    const gl = this.gl;
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.framebuffer);
    gl.clearColor(0, 0, 0, 0);
    gl.clear(gl.COLOR_BUFFER_BIT);
  }

  // `picture` is a canvas, taken premultiplied, or an ImageBitmap made with `premultiplyAlpha: "premultiply"`.
  add(picture, weight) {
    const gl = this.gl;
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this.source);
    gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
    gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, picture);
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.framebuffer);
    gl.useProgram(this.addProgram);
    gl.uniform1i(gl.getUniformLocation(this.addProgram, "source"), 0);
    gl.uniform1i(gl.getUniformLocation(this.addProgram, "scale"), this.scale);
    gl.uniform1i(gl.getUniformLocation(this.addProgram, "height"), this.height);
    gl.uniform1f(gl.getUniformLocation(this.addProgram, "weight"), weight / (this.scale * this.scale));
    gl.enable(gl.BLEND);
    gl.blendFunc(gl.ONE, gl.ONE);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    gl.disable(gl.BLEND);
  }

  finish() {
    const gl = this.gl;
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, this.sum);
    gl.useProgram(this.resolveProgram);
    gl.uniform1i(gl.getUniformLocation(this.resolveProgram, "sum"), 0);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    return this.canvas;
  }
}

function texture(gl) {
  const handle = gl.createTexture();
  gl.bindTexture(gl.TEXTURE_2D, handle);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
  gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  return handle;
}

function program(gl, fragment) {
  const handle = gl.createProgram();
  for (const [type, source] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, fragment]]) {
    const shader = gl.createShader(type);
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader));
    gl.attachShader(handle, shader);
  }
  gl.linkProgram(handle);
  if (!gl.getProgramParameter(handle, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(handle));
  return handle;
}
