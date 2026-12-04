import { channels } from "../common/color.js";
import { curves } from "../common/ease.js";
import { keyed } from "../common/keys.js";
import { FONT } from "../common/text.js";

export const kind = "canvas";
export const quality = { supersample: 2, blur: 5 };
// The arguments that take a file, each with the extensions of a file that reads the files beside it.
export const files = { media: [], studio: [] };
export const defaults = {
  media: null,
  in: 0,
  speed: 1,
  crop: null,
  move: "hero",
  keys: null,
  finish: "natural",
  fit: 0.8,
  island: null,
  light: 1,
  studio: "dark",
};

// The model's sizes in units of 0.1 m: a phone 71.5 x 149.6 x 8.25 mm.
const WIDTH = 0.715;
const HEIGHT = 1.496;
const DEPTH = 0.0825;
const CORNER = 0.112;
const BEVEL = 0.012;
const SCREEN_WIDTH = 0.655;
const SCREEN_CORNER = 0.088;
// The screen picture in pixels.
const PICTURE = [1206, 2622];
const FIELD = 24;

// Frame and back colours.
const FINISHES = {
  natural: ["#b9b4aa", "#cbc7bf"],
  black: ["#3a3a3d", "#2b2b2e"],
  white: ["#dddbd6", "#efeeeb"],
  desert: ["#c6ab8f", "#d8c4ae"],
  blue: ["#4b5a6e", "#5b6b81"],
};

const IMAGES = ["png", "jpg", "jpeg"];
const VIDEOS = ["mp4", "mov", "webm"];
const POSE_NAMES = ["rx", "ry", "rz", "x", "y", "s"];
const MOVES = ["hero", "turn", "orbit", "float", "tilt", "still"];

// The path of keys of `move` over `duration` seconds, or for `float` a function of time.
function path(move, duration) {
  const k1 = Math.min(1.6, 0.55 * duration);
  const settle = Math.min(2.2, 0.7 * duration);
  switch (move) {
    case "hero":
      return [
        { at: 0, ry: -44, rx: 18, rz: -7, y: -1.15, s: 0.9 },
        { at: k1, ry: -14, rx: 5, rz: -1.5, y: 0, s: 1, ease: "expoOut" },
        { at: duration, ry: 7, rx: 2, rz: 0, y: 0.012, s: 1.03, ease: "sineInOut" },
      ];
    case "turn":
      return [
        { at: 0, ry: 196, rx: 10, rz: 2, s: 0.94 },
        { at: settle, ry: -10, rx: 4, rz: 0, s: 1, ease: "expoInOut" },
        { at: duration, ry: 4, rx: 2, s: 1.02, ease: "sineInOut" },
      ];
    case "orbit":
      return [
        { at: 0, ry: -30, rx: 8 },
        { at: duration, ry: 330, rx: 8, ease: "linear" },
      ];
    case "tilt":
      return [
        { at: 0, ry: -26, rx: 7, rz: -2, s: 1 },
        { at: duration, ry: -16, rx: 4, rz: -1, s: 1.03, ease: "sineInOut" },
      ];
    case "float":
      return (time) => ({
        ry: 9 * Math.sin((2 * Math.PI * time) / 6),
        rx: 4 + 2 * Math.sin((2 * Math.PI * time) / 4.5),
        y: 0.012 * Math.sin((2 * Math.PI * time) / 3.2),
      });
    default:
      return [{ at: 0 }];
  }
}

function number(name, value, low = -Infinity) {
  if (typeof value !== "number" || !Number.isFinite(value) || value <= low) {
    throw new Error(`${name}: expected a number${low > -Infinity ? ` above ${low}` : ""}, found ${JSON.stringify(value)}`);
  }
  return value;
}

function checkedCrop(crop) {
  if (crop === null) return null;
  const valid = Array.isArray(crop) && crop.length === 4 && crop.every((value) => typeof value === "number" && Number.isFinite(value));
  if (!valid || crop[2] <= 0 || crop[3] <= 0) {
    throw new Error(`crop: expected [x, y, width, height] in media pixels, width and height above 0, found ${JSON.stringify(crop)}`);
  }
  return crop;
}

// The kind of file `media` is by its extension, "image" or "video". It must be a file the tool serves.
function mediaKind(media) {
  if (typeof media !== "string") throw new Error(`media: expected the absolute path of an image or a video, found ${JSON.stringify(media)}`);
  const extension = media.split(".").pop().toLowerCase();
  if (!IMAGES.includes(extension) && !VIDEOS.includes(extension)) {
    throw new Error(`media: expected a .png, .jpg, .mp4, .mov or .webm file, found ${JSON.stringify(media)}`);
  }
  if (!/^\/a\/\d+\//.test(media)) throw new Error(`media: expected an absolute path, found ${JSON.stringify(media)}`);
  return IMAGES.includes(extension) ? "image" : "video";
}

// A rounded rectangle centred on the origin.
function roundedRectangle(THREE, width, height, radius) {
  const shape = new THREE.Shape();
  const x = width / 2;
  const y = height / 2;
  shape.moveTo(-x + radius, -y);
  shape.lineTo(x - radius, -y);
  shape.quadraticCurveTo(x, -y, x, -y + radius);
  shape.lineTo(x, y - radius);
  shape.quadraticCurveTo(x, y, x - radius, y);
  shape.lineTo(-x + radius, y);
  shape.quadraticCurveTo(-x, y, -x, y - radius);
  shape.lineTo(-x, -y + radius);
  shape.quadraticCurveTo(-x, -y, -x + radius, -y);
  return shape;
}

// A flat rounded rectangle facing +z whose texture coordinates span it once.
function plate(THREE, width, height, radius) {
  const geometry = new THREE.ShapeGeometry(roundedRectangle(THREE, width, height, radius), 32);
  const positions = geometry.attributes.position;
  const uv = geometry.attributes.uv;
  for (let index = 0; index < positions.count; index++) {
    uv.setXY(index, positions.getX(index) / width + 0.5, positions.getY(index) / height + 0.5);
  }
  return geometry;
}

function roundedPath(context, x, y, width, height, radius) {
  context.beginPath();
  context.roundRect(x, y, width, height, radius);
}

// The screen when there is no media: an app's home in blue.
function placeholder(context) {
  const [width, height] = PICTURE;
  const gradient = context.createLinearGradient(0, 0, width, height);
  gradient.addColorStop(0, "#4f8cff");
  gradient.addColorStop(1, "#1b5fe0");
  context.fillStyle = gradient;
  context.fillRect(0, 0, width, height);
  context.textBaseline = "alphabetic";
  context.fillStyle = "#ffffff";
  context.font = `800 120px ${FONT}`;
  context.fillText("Overview", 90, 420);
  context.fillStyle = "rgba(255, 255, 255, 0.7)";
  context.font = `500 56px ${FONT}`;
  context.fillText("Everything in one place", 90, 510);
  ["Projects", "Tasks", "Notes", "Files"].forEach((name, index) => {
    const top = 640 + index * 420;
    context.fillStyle = "#ffffff";
    roundedPath(context, 70, top, width - 140, 360, 56);
    context.fill();
    context.fillStyle = "#e8f0ff";
    context.beginPath();
    context.arc(210, top + 180, 80, 0, Math.PI * 2);
    context.fill();
    context.fillStyle = "#3182f6";
    context.beginPath();
    context.arc(210, top + 180, 36, 0, Math.PI * 2);
    context.fill();
    context.fillStyle = "#6b7684";
    context.font = `600 56px ${FONT}`;
    context.fillText(name, 340, top + 150);
    context.fillStyle = "#191f28";
    context.font = `800 76px ${FONT}`;
    context.fillText("1,234", 340, top + 250);
  });
}

// The part of the `crop` of a `width` by `height` source that fills the screen picture, cut on the side that overflows.
function cover(crop, width, height) {
  const [x, y, w, h] = crop ?? [0, 0, width, height];
  const aspect = PICTURE[0] / PICTURE[1];
  if (w / h > aspect) return [x + (w - h * aspect) / 2, y, h * aspect, h];
  return [x, y + (h - w / aspect) / 2, w, w / aspect];
}

// A phone model built in code that shows a screenshot or a recording and turns under studio lights.
export default async function phone({ canvas, w, h, fps, duration, args, image, video, seek }) {
  const { media, in: start, speed, crop, move, keys, finish, fit, light, studio } = { ...defaults, ...args };
  const { THREE, renderer: makeRenderer, environment, pose, checkedKeys } = await import("../common/studio.js");
  const mediaType = media === null ? null : mediaKind(media);
  number("in", start);
  number("speed", speed);
  number("fit", fit, 0);
  if (typeof light !== "number" || !(light >= 0)) throw new Error(`light: expected a number from 0, found ${JSON.stringify(light)}`);
  checkedCrop(crop);
  if (!MOVES.includes(move)) throw new Error(`move: expected one of ${MOVES.join(", ")}, found ${JSON.stringify(move)}`);
  const island = args.island ?? media === null;
  if (typeof island !== "boolean") throw new Error(`island: expected true or false, found ${JSON.stringify(island)}`);
  const swatch = document.createElement("canvas").getContext("2d");
  let colours;
  if (typeof finish === "string" && Object.hasOwn(FINISHES, finish)) {
    colours = FINISHES[finish];
  } else if (typeof finish === "string" && CSS.supports("color", finish)) {
    colours = [finish, finish];
  } else {
    throw new Error(`finish: expected ${Object.keys(FINISHES).join(", ")} or a CSS colour, found ${JSON.stringify(finish)}`);
  }
  const route = keys === null ? path(move, duration) : checkedKeys(keys, POSE_NAMES, curves);

  const source = media === null ? null : await (mediaType === "image" ? image : video)(media).catch((error) => {
    throw new Error(`media: ${error.message}`);
  });
  const color = (css) => {
    const [red, green, blue] = channels(swatch, css);
    return new THREE.Color().setRGB(red / 255, green / 255, blue / 255, THREE.SRGBColorSpace);
  };

  const renderer = makeRenderer(canvas);
  const scene = new THREE.Scene();
  scene.environment = await environment(renderer, studio);
  scene.environmentIntensity = light;
  const sun = new THREE.DirectionalLight(0xffffff, 1.6 * light);
  sun.position.set(-2.5, 3, 4);
  scene.add(sun);

  const tangent = Math.tan(((FIELD / 2) * Math.PI) / 180);
  const distance = Math.max(HEIGHT / (fit * 2 * tangent), WIDTH / (Math.min(0.9, fit + 0.05) * 2 * tangent * (w / h)));
  const camera = new THREE.PerspectiveCamera(FIELD, w / h, 0.1, 100);
  camera.position.set(0, 0, distance);
  camera.lookAt(0, 0, 0);

  // The screen picture.
  const picture = document.createElement("canvas");
  [picture.width, picture.height] = PICTURE;
  const context = picture.getContext("2d");
  const texture = new THREE.CanvasTexture(picture);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.anisotropy = renderer.capabilities.getMaxAnisotropy();
  texture.minFilter = THREE.LinearMipmapLinearFilter;

  function paint() {
    context.fillStyle = "#000000";
    context.fillRect(0, 0, ...PICTURE);
    if (source === null) {
      placeholder(context);
    } else {
      const width = source.videoWidth ?? source.naturalWidth;
      const height = source.videoHeight ?? source.naturalHeight;
      context.drawImage(source, ...cover(crop, width, height), 0, 0, ...PICTURE);
    }
    if (island) {
      context.fillStyle = "#000000";
      roundedPath(context, (PICTURE[0] - 380) / 2, 34, 380, 112, 56);
      context.fill();
    }
    texture.needsUpdate = true;
  }

  // The model.
  const [frameColour, backColour] = colours;
  const metal = new THREE.MeshPhysicalMaterial({ color: color(frameColour), metalness: 1, roughness: 0.3 });
  const back = new THREE.MeshPhysicalMaterial({
    color: color(backColour),
    metalness: 0,
    roughness: 0.5,
    clearcoat: 0.35,
    clearcoatRoughness: 0.45,
  });
  const model = new THREE.Group();

  // The extrusion's walls lie `BEVEL` outside its shape and its faces `BEVEL` beyond its depth.
  const body = new THREE.Mesh(
    new THREE.ExtrudeGeometry(roundedRectangle(THREE, WIDTH - 2 * BEVEL, HEIGHT - 2 * BEVEL, CORNER - BEVEL), {
      depth: DEPTH - 2 * BEVEL,
      bevelEnabled: true,
      bevelThickness: BEVEL,
      bevelSize: BEVEL,
      bevelSegments: 10,
      curveSegments: 64,
    }),
    [back, metal],
  );
  body.position.z = -(DEPTH - 2 * BEVEL) / 2;
  model.add(body);

  const front = DEPTH / 2;
  const faceSize = [WIDTH - 2 * BEVEL, HEIGHT - 2 * BEVEL, CORNER - BEVEL];
  const face = new THREE.Mesh(
    plate(THREE, ...faceSize),
    new THREE.MeshPhysicalMaterial({ color: 0x050506, roughness: 0.18, clearcoat: 1, clearcoatRoughness: 0.05 }),
  );
  face.position.z = front + 0.0004;
  const screen = new THREE.Mesh(
    plate(THREE, SCREEN_WIDTH, (SCREEN_WIDTH * PICTURE[1]) / PICTURE[0], SCREEN_CORNER),
    new THREE.MeshBasicMaterial({ map: texture, toneMapped: false }),
  );
  screen.position.z = front + 0.0009;
  const glass = new THREE.Mesh(
    plate(THREE, ...faceSize),
    new THREE.MeshStandardMaterial({
      color: 0x000000,
      roughness: 0.04,
      envMapIntensity: 0.55,
      transparent: true,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
    }),
  );
  glass.position.z = front + 0.0014;
  model.add(face, screen, glass);

  // Side buttons: [side, centre height, length].
  for (const [side, y, length] of [[-1, 0.43, 0.045], [-1, 0.29, 0.085], [-1, 0.16, 0.085], [1, 0.27, 0.13], [1, -0.2, 0.06]]) {
    const button = new THREE.Mesh(new THREE.CapsuleGeometry(0.0085, length, 6, 16), metal);
    button.position.set(side * (WIDTH / 2 - 0.002), y, 0);
    button.scale.z = 0.75;
    model.add(button);
  }

  // The camera island, at the top left seen from the back, which is +x.
  const rear = -DEPTH / 2;
  const islandAt = [WIDTH / 2 - 0.025 - 0.155, HEIGHT / 2 - 0.025 - 0.16];
  const bump = 0.012;
  const islandPlate = new THREE.Mesh(
    new THREE.ExtrudeGeometry(roundedRectangle(THREE, 0.31 - 0.006, 0.32 - 0.006, 0.072), {
      depth: bump - 0.006,
      bevelEnabled: true,
      bevelThickness: 0.003,
      bevelSize: 0.003,
      bevelSegments: 4,
      curveSegments: 32,
    }),
    new THREE.MeshPhysicalMaterial({ color: color(backColour), roughness: 0.1, clearcoat: 1, clearcoatRoughness: 0.05 }),
  );
  islandPlate.rotation.y = Math.PI;
  islandPlate.position.set(...islandAt, rear - 0.003);
  model.add(islandPlate);

  const lensGlass = new THREE.MeshPhysicalMaterial({ color: 0x030406, roughness: 0.03, clearcoat: 1, clearcoatRoughness: 0.02 });
  const lensCentre = new THREE.MeshPhysicalMaterial({ color: 0x0b1424, metalness: 0.2, roughness: 0.15, clearcoat: 1 });
  const islandBack = rear - bump;
  // A disc of `radius` facing -z on the island's back at `dx`, `dy` from its centre, `lift` off it.
  const disc = (radius, material, dx, dy, lift) => {
    const mesh = new THREE.Mesh(new THREE.CircleGeometry(radius, 48), material);
    mesh.rotation.y = Math.PI;
    mesh.position.set(islandAt[0] + dx, islandAt[1] + dy, islandBack - lift);
    model.add(mesh);
  };
  // Seen from the back, two lenses on the right, nearer the middle of the phone, and one on the left.
  for (const [dx, dy] of [[-0.072, 0.075], [-0.072, -0.075], [0.06, 0]]) {
    const ring = new THREE.Mesh(new THREE.CylinderGeometry(0.064, 0.066, 0.014, 64), metal);
    ring.rotation.x = Math.PI / 2;
    ring.position.set(islandAt[0] + dx, islandAt[1] + dy, islandBack - 0.007);
    model.add(ring);
    disc(0.05, lensGlass, dx, dy, 0.0144);
    disc(0.022, lensCentre, dx, dy, 0.0148);
  }
  disc(0.018, new THREE.MeshBasicMaterial({ color: color("#f4ecd8") }), 0.105, 0.115, 0.0004);
  disc(0.014, new THREE.MeshBasicMaterial({ color: 0x000000 }), 0.105, -0.115, 0.0004);

  const turner = new THREE.Group();
  turner.add(model);
  const mover = new THREE.Group();
  mover.add(turner);
  scene.add(mover);

  let shown = null;
  if (source === null || source.tagName === "IMG") paint();

  return async (time, frame) => {
    if (source?.tagName === "VIDEO") {
      const at = start + (frame / fps) * speed;
      if (at !== shown) {
        await seek(source, at);
        paint();
        shown = at;
      }
    }
    pose(turner, mover, typeof route === "function" ? route(time) : keyed(route, time), HEIGHT);
    renderer.render(scene, camera);
  };
}
