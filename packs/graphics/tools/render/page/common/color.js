// `color` as [red, green, blue, alpha], red to blue from 0 to 255 and alpha from 0 to 1, read back from a 2D context,
// which writes an opaque colour as #rrggbb and any other as rgba(...).
export function channels(context, color) {
  context.fillStyle = color;
  const written = context.fillStyle;
  if (written.startsWith("#")) return [1, 3, 5].map((at) => parseInt(written.slice(at, at + 2), 16)).concat(1);
  return written.slice(written.indexOf("(") + 1, -1).split(",").map(Number);
}
