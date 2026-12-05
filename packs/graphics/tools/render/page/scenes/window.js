import { curves } from "../common/ease.js";
import { keyed } from "../common/keys.js";
import { checkedCrop, fitDistance, loaded, mediaKind, number, plate, playback, roundedPath, trace } from "../common/screen.js";
import { FONT } from "../common/text.js";

export const kind = "canvas";
export const quality = { supersample: 2, blur: 5 };
// The arguments that take a file, each with the extensions of a file that reads the files beside it.
export const files = { media: [] };
export const defaults = {
  media: null,
  in: 0,
  speed: 1,
  crop: null,
  chrome: "browser",
  url: "example.com",
  title: "",
  appearance: "light",
  move: "rise",
  keys: null,
  fit: 0.8,
  shadow: 0.35,
};

// Sizes in pixels of a screen 1920 wide, scaled with the screen's width.
export const BASIS = 1920;
export const BARS = { browser: 88, app: 56, none: 0 };
export const CORNER = 20;
const BORDER = 2;
const LIGHT_RADIUS = 12;
const LIGHT_STEP = 40;
const LIGHT_LEFT = 36;
const FIELD_SHARE = 0.42;
const FIELD_HEIGHT = 52;
const FIELD_CORNER = 14;
const TEXT_SIZE = 26;
// The shadow's blur, its standard deviation, and its offset down.
const SHADOW_BLUR = 36;
const SHADOW_DROP = 28;
// The shadow's picture in pixels per pixel of the window's.
const SHADOW_SCALE = 0.25;
// The longest side of the screen picture.
export const LONGEST = 3840;
// The placeholder screen's picture.
const PLACEHOLDER = [1920, 1080];
const FIELD_OF_VIEW = 24;

const LIGHTS = ["#ff5f57", "#febc2e", "#28c840"];
// The bar's colours: the bar, the address field, its text and the title, the line under the bar, the window's border.
const APPEARANCES = {
  light: { bar: "#f2f2f4", field: "#e3e3e6", text: "#3c3c43", separator: "#d4d4d8", border: "rgba(0, 0, 0, 0.22)" },
  dark: { bar: "#2c2c2e", field: "#3a3a3c", text: "#e5e5ea", separator: "#1c1c1e", border: "rgba(255, 255, 255, 0.16)" },
};

const CHROMES = Object.keys(BARS);
const POSE_NAMES = ["rx", "ry", "rz", "x", "y", "s"];
const MOVES = ["rise", "tilt", "push", "float", "still"];

// The screen picture's size in pixels for a `width` by `height` source: the source's own size, scaled down to at most
// `LONGEST` on its longer side.
export function screenSize(width, height) {
  const scale = Math.min(1, LONGEST / Math.max(width, height));
  return [Math.max(1, Math.round(width * scale)), Math.max(1, Math.round(height * scale))];
}

// The window's picture for a screen `width` pixels wide under `chrome`: the bar's height and the corner radius in
// pixels, whole numbers.
export function chromeSize(width, chrome) {
  const unit = width / BASIS;
  return { bar: Math.round(BARS[chrome] * unit), corner: Math.max(1, Math.round(CORNER * unit)), unit };
}

// The path of keys of `move` over `duration` seconds, or for `float` a function of time.
function path(move, duration) {
  const k1 = Math.min(1.4, 0.5 * duration);
  switch (move) {
    case "rise":
      return [
        { at: 0, rx: 18, ry: -6, y: -0.55, s: 0.92 },
        { at: k1, rx: 4, ry: -2, y: 0, s: 1, ease: "expoOut" },
        { at: duration, rx: 2, ry: 2, y: 0.01, s: 1.02, ease: "sineInOut" },
      ];
    case "tilt":
      return [
        { at: 0, ry: -18, rx: 8, rz: -1, s: 0.96 },
        { at: duration, ry: -12, rx: 5, rz: 0, s: 0.98, ease: "sineInOut" },
      ];
    case "push":
      return [
        { at: 0, s: 1 },
        { at: duration, s: 1.08, ease: "sineInOut" },
      ];
    case "float":
      return (time) => ({
        ry: 4 * Math.sin((2 * Math.PI * time) / 6),
        rx: 3 + 1.5 * Math.sin((2 * Math.PI * time) / 4.5),
        y: 0.01 * Math.sin((2 * Math.PI * time) / 3.2),
      });
    default:
      return [{ at: 0 }];
  }
}

// The screen when there is no media: a dashboard of an app, 1920 x 1080.
function placeholder(context) {
  const [width, height] = PLACEHOLDER;
  context.fillStyle = "#ffffff";
  context.fillRect(0, 0, width, height);
  context.textBaseline = "alphabetic";
  context.fillStyle = "#f2f4f6";
  context.fillRect(0, 0, 360, height);
  context.fillStyle = "#3182f6";
  roundedPath(context, 48, 52, 56, 56, 16);
  context.fill();
  context.fillStyle = "#191f28";
  context.font = `700 34px ${FONT}`;
  context.fillText("Workspace", 124, 92);
  ["Overview", "Projects", "Tasks", "Reports", "Settings"].forEach((name, index) => {
    const top = 180 + index * 76;
    const chosen = index === 0;
    if (chosen) {
      context.fillStyle = "#e8f0ff";
      roundedPath(context, 24, top, 312, 60, 14);
      context.fill();
    }
    context.fillStyle = chosen ? "#3182f6" : "#b0b8c1";
    context.beginPath();
    context.arc(64, top + 30, 12, 0, Math.PI * 2);
    context.fill();
    context.fillStyle = chosen ? "#3182f6" : "#4e5968";
    context.font = `600 28px ${FONT}`;
    context.fillText(name, 96, top + 40);
  });
  context.fillStyle = "#191f28";
  context.font = `800 64px ${FONT}`;
  context.fillText("Overview", 440, 150);
  context.fillStyle = "#6b7684";
  context.font = `500 30px ${FONT}`;
  context.fillText("Everything in one place", 440, 200);
  [["Projects", "128"], ["Tasks", "1,234"], ["Notes", "56"], ["Files", "2,048"]].forEach(([name, value], index) => {
    const left = 440 + index * 358;
    context.fillStyle = "#f2f4f6";
    roundedPath(context, left, 250, 326, 180, 28);
    context.fill();
    context.fillStyle = "#6b7684";
    context.font = `600 28px ${FONT}`;
    context.fillText(name, left + 36, 314);
    context.fillStyle = "#191f28";
    context.font = `800 56px ${FONT}`;
    context.fillText(value, left + 36, 392);
  });
  context.fillStyle = "#f2f4f6";
  roundedPath(context, 440, 470, 1400, 530, 28);
  context.fill();
  context.fillStyle = "#191f28";
  context.font = `700 32px ${FONT}`;
  context.fillText("Activity", 476, 534);
  [42, 58, 51, 73, 66, 94, 61, 70, 55, 82, 77, 88].forEach((value, index) => {
    const tall = 3.4 * value;
    context.fillStyle = index === 5 ? "#3182f6" : "#d1d6db";
    roundedPath(context, 499 + index * 110.6, 960 - tall, 64, tall, [12, 12, 0, 0]);
    context.fill();
  });
}

// A desktop or browser window that shows a screenshot or a recording, posed in 3D over a soft shadow. Every material
// is unlit, so the screen's pixels are drawn as they are.
export default async function windowMockup({ canvas, w, h, fps, duration, args, image, video, seek }) {
  const { media, in: start, speed, crop, chrome, url, title, appearance, move, keys, fit, shadow } = { ...defaults, ...args };
  const { THREE, renderer: makeRenderer, pose, checkedKeys } = await import("../common/studio.js");
  const mediaType = media === null ? null : mediaKind(media);
  number("in", start);
  number("speed", speed);
  number("fit", fit, 0);
  checkedCrop(crop);
  if (!CHROMES.includes(chrome)) throw new Error(`chrome: expected one of ${CHROMES.join(", ")}, found ${JSON.stringify(chrome)}`);
  if (!Object.hasOwn(APPEARANCES, appearance)) {
    throw new Error(`appearance: expected one of ${Object.keys(APPEARANCES).join(", ")}, found ${JSON.stringify(appearance)}`);
  }
  if (typeof shadow !== "number" || !(shadow >= 0 && shadow <= 1)) throw new Error(`shadow: expected a number from 0 to 1, found ${JSON.stringify(shadow)}`);
  if (!MOVES.includes(move)) throw new Error(`move: expected one of ${MOVES.join(", ")}, found ${JSON.stringify(move)}`);
  const route = keys === null ? path(move, duration) : checkedKeys(keys, POSE_NAMES, curves);
  const colours = APPEARANCES[appearance];

  const source = media === null ? null : await loaded(media, mediaType, { image, video });
  const region = source === null ? null : crop ?? [0, 0, source.videoWidth ?? source.naturalWidth, source.videoHeight ?? source.naturalHeight];
  const [width, height] = source === null ? PLACEHOLDER : screenSize(region[2], region[3]);
  const { bar, corner, unit } = chromeSize(width, chrome);
  const tall = bar + height;

  // The window's picture: the bar over the screen, in one texture.
  const picture = document.createElement("canvas");
  [picture.width, picture.height] = [width, tall];
  const context = picture.getContext("2d");

  function paintBar() {
    if (bar === 0) return;
    context.fillStyle = colours.bar;
    context.fillRect(0, 0, width, bar);
    LIGHTS.forEach((light, index) => {
      context.fillStyle = light;
      context.beginPath();
      context.arc((LIGHT_LEFT + index * LIGHT_STEP) * unit, bar / 2, LIGHT_RADIUS * unit, 0, Math.PI * 2);
      context.fill();
    });
    context.textAlign = "center";
    context.textBaseline = "middle";
    context.font = `${chrome === "browser" ? 500 : 600} ${TEXT_SIZE * unit}px ${FONT}`;
    context.fillStyle = colours.text;
    if (chrome === "browser") {
      const fieldWidth = FIELD_SHARE * width;
      const fieldHeight = FIELD_HEIGHT * unit;
      context.save();
      context.fillStyle = colours.field;
      roundedPath(context, (width - fieldWidth) / 2, (bar - fieldHeight) / 2, fieldWidth, fieldHeight, FIELD_CORNER * unit);
      context.fill();
      context.clip();
      context.fillStyle = colours.text;
      context.fillText(url, width / 2, bar / 2);
      context.restore();
    } else {
      context.fillText(title, width / 2, bar / 2);
    }
    context.textAlign = "start";
    context.textBaseline = "alphabetic";
    context.fillStyle = colours.separator;
    context.fillRect(0, bar - Math.max(1, unit), width, Math.max(1, unit));
  }

  function paint() {
    context.fillStyle = "#000000";
    context.fillRect(0, bar, width, height);
    if (source === null) {
      context.save();
      context.translate(0, bar);
      placeholder(context);
      context.restore();
    } else {
      context.drawImage(source, ...region, 0, bar, width, height);
    }
    paintBar();
    const line = Math.max(1, BORDER * unit);
    context.save();
    context.translate(width / 2, tall / 2);
    context.beginPath();
    trace(context, width - line, tall - line, Math.max(0, corner - line / 2));
    context.restore();
    context.strokeStyle = colours.border;
    context.lineWidth = line;
    context.stroke();
    texture.needsUpdate = true;
  }

  const renderer = makeRenderer(canvas);
  const scene = new THREE.Scene();
  const texture = new THREE.CanvasTexture(picture);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.anisotropy = renderer.capabilities.getMaxAnisotropy();
  texture.minFilter = THREE.LinearMipmapLinearFilter;

  // In world units the window is 1 wide.
  const windowHeight = tall / width;
  const camera = new THREE.PerspectiveCamera(FIELD_OF_VIEW, w / h, 0.05, 100);
  camera.position.set(0, 0, fitDistance(FIELD_OF_VIEW, w / h, 1, windowHeight, fit, Math.min(0.9, fit + 0.05)));
  camera.lookAt(0, 0, 0);

  const model = new THREE.Group();
  model.add(new THREE.Mesh(plate(THREE, 1, windowHeight, corner / width), new THREE.MeshBasicMaterial({ map: texture, toneMapped: false })));

  if (shadow > 0) {
    const margin = 3 * SHADOW_BLUR * unit;
    const shade = document.createElement("canvas");
    shade.width = Math.max(1, Math.round((width + 2 * margin) * SHADOW_SCALE));
    shade.height = Math.max(1, Math.round((tall + 2 * margin) * SHADOW_SCALE));
    const ink = shade.getContext("2d");
    ink.filter = `blur(${SHADOW_BLUR * unit * SHADOW_SCALE}px)`;
    ink.fillStyle = "#000000";
    roundedPath(ink, margin * SHADOW_SCALE, margin * SHADOW_SCALE, width * SHADOW_SCALE, tall * SHADOW_SCALE, corner * SHADOW_SCALE);
    ink.fill();
    const map = new THREE.CanvasTexture(shade);
    const plane = new THREE.Mesh(
      new THREE.PlaneGeometry((width + 2 * margin) / width, (tall + 2 * margin) / width),
      new THREE.MeshBasicMaterial({ map, transparent: true, opacity: shadow, depthWrite: false, toneMapped: false }),
    );
    plane.position.set(0, -(SHADOW_DROP * unit) / width, -0.002);
    model.add(plane);
  }

  const turner = new THREE.Group();
  turner.add(model);
  const mover = new THREE.Group();
  mover.add(turner);
  scene.add(mover);

  const follow = playback(source, paint, { start, speed, fps, seek });

  return async (time, frame) => {
    await follow(frame);
    pose(turner, mover, typeof route === "function" ? route(time) : keyed(route, time), windowHeight);
    renderer.render(scene, camera);
  };
}
