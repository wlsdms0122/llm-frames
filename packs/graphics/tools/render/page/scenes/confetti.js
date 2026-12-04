import { clamp } from "../common/ease.js";
import { between, seeded } from "../common/random.js";

export const kind = "canvas";
export const quality = { supersample: 2, blur: 5 };
export const defaults = {
  mode: "burst",
  at: 0.1,
  x: 0.5,
  y: 0.55,
  count: null,
  colors: ["#3182F6", "#5BC0FF", "#FFD23F", "#FF6B9A", "#34C77B", "#8B5CF6"],
  size: 0.022,
  power: 1,
  gravity: 1,
  spread: 360,
  seed: 7,
  fade: 0.4,
};

const COUNTS = { burst: 160, cannons: 220, rain: 140 };
const BACK_BRIGHTNESS = 0.82;
const FADE_IN = 0.08;
const RIBBON_SEGMENTS = 10;

const radians = (degrees) => (degrees * Math.PI) / 180;

// `color` as [red, green, blue, alpha], read back from a 2D context, which writes an opaque colour as #rrggbb and
// any other as rgba(...).
function channels(context, color) {
  context.fillStyle = color;
  const written = context.fillStyle;
  if (written.startsWith("#")) return [1, 3, 5].map((at) => parseInt(written.slice(at, at + 2), 16)).concat(1);
  return written.slice(written.indexOf("(") + 1, -1).split(",").map(Number);
}

// Paper confetti thrown from a point, from the two bottom corners or from above, each piece on the closed-form
// path of a body under gravity and air drag, so any time is drawn directly.
export default async function confetti({ canvas, w, h, ss, duration, args }) {
  const { mode, at, x, y, colors, size, power, gravity, spread, seed, fade } = { ...defaults, ...args };
  if (!(mode in COUNTS)) throw new Error(`mode: expected one of ${Object.keys(COUNTS).join(", ")}, found ${JSON.stringify(mode)}`);
  if (!Array.isArray(colors) || colors.length === 0) throw new Error("colors: expected a list of at least one colour");
  for (const color of colors) {
    if (typeof color !== "string" || !CSS.supports("color", color)) throw new Error(`colors: ${JSON.stringify(color)} is not a colour`);
  }
  const count = args.count ?? COUNTS[mode];
  if (!Number.isInteger(count) || count < 0) throw new Error(`count: expected a whole number of pieces, found ${JSON.stringify(count)}`);
  if (fade < 0) throw new Error(`fade: expected seconds from 0, found ${fade}`);

  const context = canvas.getContext("2d");
  const backs = colors.map((color) => {
    const [red, green, blue, alpha] = channels(context, color);
    return `rgba(${red * BACK_BRIGHTNESS}, ${green * BACK_BRIGHTNESS}, ${blue * BACK_BRIGHTNESS}, ${alpha})`;
  });

  const unit = size < 1 ? size * w : size;
  const g = 2.2 * h * gravity;
  const random = seeded(seed);
  const pieces = [];
  for (let index = 0; index < count; index++) {
    const color = Math.floor(random() * colors.length);
    const shape = random();
    const piece = {
      color,
      shape: shape < 0.62 ? "square" : shape < 0.62 + 0.38 * 0.6 ? "ribbon" : "circle",
      size: unit * between(random, 0.6, 1.4),
      drag: between(random, 1.4, 3.0),
      spin: between(random, -7, 7),
      flip: between(random, 4, 13),
      phase: between(random, 0, Math.PI * 2),
      wobble: between(random, 8, 26),
      angle: between(random, 0, Math.PI * 2),
    };
    if (mode === "burst") {
      const direction = radians(-90 + between(random, -spread / 2, spread / 2));
      const speed = h * between(random, 0.6, 2.2) * power;
      piece.start = at + between(random, 0, 0.04);
      piece.x = x * w;
      piece.y = y * h;
      piece.vx = Math.cos(direction) * speed;
      piece.vy = Math.sin(direction) * speed - 0.5 * h;
    } else if (mode === "cannons") {
      const left = index % 2 === 0;
      const direction = radians((left ? -62 : -118) + between(random, -17, 17));
      const speed = h * between(random, 1.6, 2.9) * power;
      piece.start = at + between(random, 0, 0.06);
      piece.x = left ? -unit : w + unit;
      piece.y = 1.02 * h;
      piece.vx = Math.cos(direction) * speed;
      piece.vy = Math.sin(direction) * speed;
    } else {
      piece.start = at + between(random, 0, Math.max(0.1, duration - at - 1.2));
      piece.x = between(random, 0, w);
      piece.y = -3 * unit;
      piece.vx = between(random, -0.05 * w, 0.05 * w);
      piece.vy = between(random, 0, 0.15 * h);
      piece.drag = between(random, 2.6, 4.0);
    }
    pieces.push(piece);
  }

  function ribbon(piece, elapsed) {
    const length = 1.6 * piece.size;
    context.beginPath();
    for (let segment = 0; segment <= RIBBON_SEGMENTS; segment++) {
      const q = segment / RIBBON_SEGMENTS;
      const pointX = -length / 2 + length * q;
      const pointY = Math.sin(2 * Math.PI * q + 6 * elapsed) * 0.28 * piece.size;
      if (segment === 0) context.moveTo(pointX, pointY);
      else context.lineTo(pointX, pointY);
    }
    context.lineWidth = 0.26 * piece.size;
    context.lineCap = "round";
    context.lineJoin = "round";
    context.stroke();
  }

  function drawPiece(piece, time, ending) {
    const elapsed = time - piece.start;
    if (elapsed <= 0) return;
    const decay = 1 - Math.exp(-piece.drag * elapsed);
    const left = piece.x + (piece.vx * decay) / piece.drag + Math.sin(3 * elapsed + piece.phase) * piece.wobble;
    const top = piece.y + ((piece.vy - g / piece.drag) * decay) / piece.drag + (g * elapsed) / piece.drag;
    if (top > h + 3 * piece.size || left < -0.2 * w || left > 1.2 * w) return;
    let squash = Math.cos(piece.flip * elapsed + piece.phase);
    if (Math.abs(squash) < 0.08) squash = 0.08;
    const color = squash < 0 ? backs[piece.color] : colors[piece.color];
    context.save();
    context.globalAlpha = clamp(elapsed / FADE_IN) * ending;
    context.translate(left, top);
    context.rotate(piece.angle + piece.spin * elapsed);
    context.scale(1, squash);
    context.fillStyle = color;
    context.strokeStyle = color;
    if (piece.shape === "square") {
      context.fillRect(-piece.size / 2, -0.32 * piece.size, piece.size, 0.64 * piece.size);
    } else if (piece.shape === "circle") {
      context.beginPath();
      context.arc(0, 0, 0.36 * piece.size, 0, Math.PI * 2);
      context.fill();
    } else {
      ribbon(piece, elapsed);
    }
    context.restore();
  }

  return (time) => {
    context.setTransform(1, 0, 0, 1, 0, 0);
    context.clearRect(0, 0, canvas.width, canvas.height);
    context.setTransform(ss, 0, 0, ss, 0, 0);
    const ending = fade > 0 ? clamp((duration - time) / fade) : time < duration ? 1 : 0;
    if (ending <= 0) return;
    for (const piece of pieces) drawPiece(piece, time, ending);
  };
}
