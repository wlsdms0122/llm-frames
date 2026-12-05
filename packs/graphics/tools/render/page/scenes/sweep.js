import { color as themed } from "../common/color.js";
import { clamp, curves, ease } from "../common/ease.js";

export const kind = "canvas";
export const quality = { supersample: 2, blur: 5 };
export const defaults = {
  kind: "bars",
  colors: ["#3182F6", "#191F28"],
  dir: "right",
  count: null,
  angle: 16,
  x: 0.5,
  y: 0.5,
  ease: "expoInOut",
};

const KINDS = ["bars", "circle", "stripes", "split"];

// A wipe that covers the whole picture at the middle of its duration: each colour is a layer that comes in, the back
// one first, and goes out the other side, the back one last.
export default async function sweep({ canvas, w, h, ss, fps, frames, duration, args }) {
  const { kind: shape, colors: given, dir, angle, x, y, ease: curve } = { ...defaults, ...args };
  if (!KINDS.includes(shape)) throw new Error(`kind: expected one of ${KINDS.join(", ")}, found ${JSON.stringify(shape)}`);
  if (!(curve in curves)) throw new Error(`ease: no curve is named ${JSON.stringify(curve)}`);
  if (dir !== "left" && dir !== "right") throw new Error(`dir: expected left or right, found ${JSON.stringify(dir)}`);
  if (!Array.isArray(given) || given.length === 0) throw new Error("colors: expected a list of at least one colour");
  const colors = given.map((value, index) => themed(value, `colors[${index}]`));
  const count = args.count ?? (shape === "stripes" ? 9 : 5);
  const direction = dir === "right" ? 1 : -1;
  const layers = colors.length;
  const middle = duration / 2;
  // The cover holds over the shutter of the frames nearest the middle: the frame there, or the two either side of it.
  const hold = (0.5 + Math.abs(middle * fps - Math.round(middle * fps))) / fps;
  const maxDelay = { bars: 0.12, stripes: 0.14 }[shape] * duration || 0;
  // The time a layer has to come in, after the pieces that wait longest.
  const room = middle - hold - maxDelay;
  if (!(room > 0)) throw new Error(`duration: the layers cannot come in and cover the middle within its frames (${frames})`);
  // Layers follow each other closer the more there are, so a layer comes in over half that time at least.
  const lag = layers > 1 ? Math.min(0.06 * duration, room / 2 / (layers - 1)) : 0;
  const span = room - (layers - 1) * lag;
  const context = canvas.getContext("2d");

  // The layer's progress: 0 before it comes in, 1 when it covers, 2 when it has gone.
  function progress(time, layer, delay) {
    if (time <= middle) return ease(curve, (time - layer * lag - delay) / span);
    return 1 + ease(curve, (time - middle - hold - (layers - 1 - layer) * lag - delay) / span);
  }

  const travel = (p, distance) => (p - 1) * distance * direction;

  function bars(time, layer) {
    const slant = h * Math.tan((angle * Math.PI) / 180);
    const width = (w + slant) / count + 2;
    const distance = w + slant + width;
    for (let index = 0; index < count; index++) {
      const lead = direction === 1 ? count - 1 - index : index;
      const p = progress(time, layer, count > 1 ? (lead / (count - 1)) * maxDelay : 0);
      const left = index * width - slant + travel(p, distance);
      context.moveTo(left, h);
      context.lineTo(left + width, h);
      context.lineTo(left + width + slant, 0);
      context.lineTo(left + slant, 0);
      context.closePath();
    }
  }

  function stripes(time, layer) {
    const half = (count - 1) / 2;
    for (let index = 0; index < count; index++) {
      const p = progress(time, layer, half > 0 ? (Math.abs(index - half) / half) * maxDelay : 0);
      context.rect(travel(p, w), (index * h) / count, w, h / count + 1);
    }
  }

  function split(time, layer) {
    const p = progress(time, layer, 0);
    const closed = p <= 1 ? p : 2 - p;
    const plate = h / 2 + 1;
    context.rect(0, (closed - 1) * plate, w, plate);
    context.rect(0, h - closed * plate, w, plate);
  }

  function circle(time, layer) {
    const cx = x * w;
    const cy = y * h;
    const radius = Math.max(...[[0, 0], [w, 0], [0, h], [w, h]].map(([px, py]) => Math.hypot(px - cx, py - cy))) + 4;
    const p = progress(time, layer, 0);
    if (p <= 1) {
      context.arc(cx, cy, radius * clamp(p), 0, Math.PI * 2);
      return "nonzero";
    }
    context.rect(0, 0, w, h);
    context.arc(cx, cy, radius * (p - 1), 0, Math.PI * 2);
    return "evenodd";
  }

  const shapes = { bars, stripes, split, circle };
  return (time) => {
    context.setTransform(1, 0, 0, 1, 0, 0);
    context.clearRect(0, 0, canvas.width, canvas.height);
    context.setTransform(ss, 0, 0, ss, 0, 0);
    colors.forEach((color, layer) => {
      context.beginPath();
      const rule = shapes[shape](time, layer) ?? "nonzero";
      context.fillStyle = color;
      context.fill(rule);
    });
  };
}
