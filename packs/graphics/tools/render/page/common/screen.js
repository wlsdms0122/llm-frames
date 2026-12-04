// What the scenes that show a screenshot or a screen recording on a screen share: the checks of their arguments, the
// rounded plates they are built of, the camera distance that fits them and the painting of the recording. Three is
// passed in as `THREE`, so this module is imported in Node too.

const IMAGES = ["png", "jpg", "jpeg"];
const VIDEOS = ["mp4", "mov", "webm"];

// `value` checked as a finite number above `low`, where `low` is given.
export function number(name, value, low = -Infinity) {
  if (typeof value !== "number" || !Number.isFinite(value) || value <= low) {
    throw new Error(`${name}: expected a number${low > -Infinity ? ` above ${low}` : ""}, found ${JSON.stringify(value)}`);
  }
  return value;
}

export function checkedCrop(crop) {
  if (crop === null) return null;
  const valid = Array.isArray(crop) && crop.length === 4 && crop.every((value) => typeof value === "number" && Number.isFinite(value));
  if (!valid || crop[2] <= 0 || crop[3] <= 0) {
    throw new Error(`crop: expected [x, y, width, height] in media pixels, width and height above 0, found ${JSON.stringify(crop)}`);
  }
  return crop;
}

// The kind of file `media` is by its extension, "image" or "video". It must be a file the tool serves.
export function mediaKind(media) {
  if (typeof media !== "string") throw new Error(`media: expected the absolute path of an image or a video, found ${JSON.stringify(media)}`);
  const extension = media.split(".").pop().toLowerCase();
  if (!IMAGES.includes(extension) && !VIDEOS.includes(extension)) {
    throw new Error(`media: expected a .png, .jpg, .mp4, .mov or .webm file, found ${JSON.stringify(media)}`);
  }
  if (!/^\/a\/\d+\//.test(media)) throw new Error(`media: expected an absolute path, found ${JSON.stringify(media)}`);
  return IMAGES.includes(extension) ? "image" : "video";
}

// The image or video element of `media`, a file of `kind`, loaded with the page's `image` and `video`. A file that
// cannot be read stops naming `media`.
export function loaded(media, kind, { image, video }) {
  return (kind === "image" ? image : video)(media).catch((error) => {
    throw new Error(`media: ${error.message}`);
  });
}

// Traces a rounded rectangle centred on the origin into `path`, a THREE.Shape or a 2D context: both take the same
// moveTo, lineTo and quadraticCurveTo.
export function trace(path, width, height, radius) {
  const x = width / 2;
  const y = height / 2;
  path.moveTo(-x + radius, -y);
  path.lineTo(x - radius, -y);
  path.quadraticCurveTo(x, -y, x, -y + radius);
  path.lineTo(x, y - radius);
  path.quadraticCurveTo(x, y, x - radius, y);
  path.lineTo(-x + radius, y);
  path.quadraticCurveTo(-x, y, -x, y - radius);
  path.lineTo(-x, -y + radius);
  path.quadraticCurveTo(-x, -y, -x + radius, -y);
}

// A rounded rectangle centred on the origin.
export function roundedRectangle(THREE, width, height, radius) {
  const shape = new THREE.Shape();
  trace(shape, width, height, radius);
  return shape;
}

// A flat rounded rectangle facing +z whose texture coordinates span it once.
export function plate(THREE, width, height, radius) {
  const geometry = new THREE.ShapeGeometry(roundedRectangle(THREE, width, height, radius), 32);
  const positions = geometry.attributes.position;
  const uv = geometry.attributes.uv;
  for (let index = 0; index < positions.count; index++) {
    uv.setXY(index, positions.getX(index) / width + 0.5, positions.getY(index) / height + 0.5);
  }
  return geometry;
}

// Begins a path on `context` of a rectangle with circular corners of `radius`.
export function roundedPath(context, x, y, width, height, radius) {
  context.beginPath();
  context.roundRect(x, y, width, height, radius);
}

// The distance from which a camera of a vertical field of `field` degrees on a picture of `aspect`, width over height,
// facing a `width` by `height` rectangle at its centre, shows it at most `widthShare` of the picture's width and
// `heightShare` of its height, one of the two met exactly.
export function fitDistance(field, aspect, width, height, widthShare, heightShare) {
  const tangent = Math.tan(((field / 2) * Math.PI) / 180);
  return Math.max(height / (heightShare * 2 * tangent), width / (widthShare * 2 * tangent * aspect));
}

// Paints a screen whose `source` is not a video once, now, and gives the function of a frame's index that a recording
// follows: it moves `source` to `start` + frame / `fps` x `speed` with `seek` and paints, unless that time is already
// shown. A frame's blur samples share its index, so the recording moves with the frame alone.
export function playback(source, paint, { start, speed, fps, seek }) {
  if (source?.tagName !== "VIDEO") {
    paint();
    return async () => {};
  }
  let shown = null;
  return async (frame) => {
    const at = start + (frame / fps) * speed;
    if (at === shown) return;
    await seek(source, at);
    paint();
    shown = at;
  };
}
