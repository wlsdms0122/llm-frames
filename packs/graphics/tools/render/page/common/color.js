// The colours of the theme the request's sequence resolves with, by name, from the page's config. None in Node.
const THEME = globalThis.__config?.colors ?? {};

// `value` as a CSS colour: the name of a theme colour gives its value, and any other string is taken as CSS. A value
// that is neither throws, naming `name`.
export function color(value, name) {
  if (typeof value === "string" && Object.hasOwn(THEME, value)) return THEME[value];
  if (typeof value === "string" && CSS.supports("color", value)) return value;
  const names = Object.keys(THEME).sort().join(", ");
  throw new Error(`${name}: ${JSON.stringify(value)} is neither a theme colour (${names}) nor a CSS colour`);
}

// `color` as [red, green, blue, alpha], red to blue from 0 to 255 and alpha from 0 to 1, read through a 2D context,
// which writes an sRGB colour as #rrggbb when opaque and as rgba(...) otherwise. A colour it writes in another form,
// such as color(display-p3 ...), is drawn into one sRGB pixel and read back.
export function channels(context, color) {
  context.fillStyle = color;
  const written = context.fillStyle;
  if (written.startsWith("#")) return [1, 3, 5].map((at) => parseInt(written.slice(at, at + 2), 16)).concat(1);
  if (written.startsWith("rgba(")) return written.slice(written.indexOf("(") + 1, -1).split(",").map(Number);
  const pixel = new OffscreenCanvas(1, 1).getContext("2d", { willReadFrequently: true });
  pixel.fillStyle = color;
  pixel.fillRect(0, 0, 1, 1);
  const [red, green, blue, alpha] = pixel.getImageData(0, 0, 1, 1).data;
  return [red, green, blue, alpha / 255];
}
