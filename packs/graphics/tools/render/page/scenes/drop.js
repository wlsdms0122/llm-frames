import { color as themed } from "../common/color.js";
import { between, seeded } from "../common/random.js";
import { FONT } from "../common/text.js";

export const kind = "canvas";
export const quality = { supersample: 2, blur: 5 };
export const defaults = {
  items: ["Idea", "💸", "Draft", "Edit", "🎉", "Cut", "100%", "Mix", "Color", "✨", "Sound", "Share"],
  at: 0.1,
  every: 0.12,
  from: "top",
  floor: 0.96,
  walls: true,
  size: null,
  colors: ["#3182F6", "#FFD23F", "#FF6B9A", "#34C77B", "#8B5CF6", "#5BC0FF"],
  ink: null,
  bounce: 0.35,
  tilt: 25,
  seed: 3,
  font: FONT,
  shadow: true,
};

const FROM = {
  top: () => [0.15, 0.85],
  center: () => [0.45, 0.55],
  sides: (index) => (index % 2 === 0 ? [0.1, 0.25] : [0.75, 0.9]),
};
const SHAPES = ["pill", "circle", "box"];
const STEPS_PER_SECOND = 240;
const SPIN = 0.04;
const WHITE = "#FFFFFF";
const DARK_INK = "#191F28";
const EMOJI = /^(?:\p{Extended_Pictographic}|\p{Regional_Indicator}|[‍️\u{1F3FB}-\u{1F3FF}])+$/u;

export function isEmoji(text) {
  return [...text].length <= 3 && EMOJI.test(text);
}

// Whether `color`, a hex colour, is light enough to need dark ink.
function light(color) {
  const match = /^#([0-9a-f]{3}|[0-9a-f]{6})$/i.exec(color);
  if (!match) return false;
  const hex = match[1].length === 3 ? [...match[1]].map((digit) => digit + digit).join("") : match[1];
  const [red, green, blue] = [0, 2, 4].map((at) => {
    const channel = parseInt(hex.slice(at, at + 2), 16) / 255;
    return channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * red + 0.7152 * green + 0.0722 * blue > 0.6;
}

// The step in which something due at `time` is added: the first that starts at or after it.
function dueStep(time) {
  return Math.max(0, Math.ceil(time * STEPS_PER_SECOND - 1e-6));
}

// The chips to drop, in order: their look, size, and when and where each is let go. `measure(text, size)` gives the
// width of `text` in px at the font size `size`.
export function chips(options, w, measure) {
  const { items, at, every, from, size, colors, ink, tilt, seed } = options;
  if (!(from in FROM)) throw new Error(`from: expected one of ${Object.keys(FROM).join(", ")}, found ${JSON.stringify(from)}`);
  if (!Array.isArray(items) || items.length === 0) throw new Error("items: expected a list of at least one item");
  if (!Array.isArray(colors) || colors.length === 0) throw new Error("colors: expected a list of at least one colour");
  const random = seeded(seed);
  let painted = 0;
  return items.map((item, index) => {
    const given = typeof item === "string" ? { text: item } : item;
    if (!given || typeof given.text !== "string") {
      throw new Error(`items[${index}]: expected a string or {"text", "color", "ink", "size", "shape"}`);
    }
    const emoji = isEmoji(given.text);
    const shape = given.shape ?? (emoji ? "circle" : "pill");
    if (!SHAPES.includes(shape)) {
      throw new Error(`items[${index}].shape: expected one of ${SHAPES.join(", ")}, found ${JSON.stringify(shape)}`);
    }
    const fontSize = given.size ?? size ?? 0.06 * w;
    const height = 1.7 * fontSize;
    const color = given.color ?? (emoji ? WHITE : colors[painted++ % colors.length]);
    const [low, high] = FROM[from](index);
    return {
      text: given.text,
      shape,
      size: fontSize,
      width: shape === "circle" ? height : measure(given.text, fontSize) + 1.3 * fontSize,
      height,
      color,
      ink: given.ink ?? ink ?? (light(color) ? DARK_INK : WHITE),
      at: at + index * every,
      x: w * between(random, low, high),
      angle: (between(random, -tilt, tilt) * Math.PI) / 180,
      spin: random() < 0.5 ? -SPIN : SPIN,
    };
  });
}

// The bodies of `chips` at any time, run from 0 in fixed steps: on from the last time asked, or again from 0 when an
// earlier time is asked, so a time's world never depends on the times asked before it.
export function simulation(Matter, list, { w, h, floor, walls, bounce }) {
  const { Bodies, Body, Common, Composite, Engine } = Matter;
  const due = list.map((chip) => dueStep(chip.at));
  let engine = null;
  let bodies = [];
  let steps = 0;

  function build() {
    // Body ids order the collision pairs, so each run starts them from the same number. Sleeping stops the slow creep
    // of resting chips, so a pile comes to rest.
    Common._nextId = 0;
    engine = Engine.create({ gravity: { x: 0, y: 1, scale: (0.0019 * h) / 1000 }, enableSleeping: true });
    const ground = { isStatic: true, friction: 0.6 };
    const fixed = [Bodies.rectangle(w / 2, floor * h + 200, 3 * w, 400, ground)];
    if (walls) fixed.push(Bodies.rectangle(-200, h / 2, 400, 4 * h, ground), Bodies.rectangle(w + 200, h / 2, 400, 4 * h, ground));
    Composite.add(engine.world, fixed);
    bodies = [];
    steps = 0;
  }

  function add(chip) {
    const options = { restitution: bounce, friction: 0.4, frictionAir: 0.012, density: 0.002, angle: chip.angle };
    const body =
      chip.shape === "circle"
        ? Bodies.circle(chip.x, -chip.height, chip.height / 2, options)
        : Bodies.rectangle(chip.x, -chip.height, chip.width, chip.height, {
            ...options,
            chamfer: { radius: chip.shape === "pill" ? chip.height / 2 - 0.5 : 0.18 * chip.height },
          });
    Body.setAngularVelocity(body, chip.spin);
    Composite.add(engine.world, body);
    bodies.push(body);
  }

  return (time) => {
    const target = dueStep(time);
    if (engine === null || target < steps) build();
    while (steps < target) {
      while (bodies.length < list.length && due[bodies.length] <= steps) add(list[bodies.length]);
      Engine.update(engine, 1000 / STEPS_PER_SECOND);
      steps++;
    }
    return bodies;
  };
}

// `options` with each colour it gives, `colors`, `ink` and an item's `color` and `ink`, as a CSS colour.
function painted(options) {
  const { colors, ink, items } = options;
  const item = (value, index) => {
    if (!value || typeof value !== "object") return value;
    const own = { ...value };
    for (const key of ["color", "ink"]) if (own[key] !== undefined) own[key] = themed(own[key], `items[${index}].${key}`);
    return own;
  };
  return {
    ...options,
    colors: Array.isArray(colors) ? colors.map((value, index) => themed(value, `colors[${index}]`)) : colors,
    ink: ink === null ? null : themed(ink, "ink"),
    items: Array.isArray(items) ? items.map(item) : items,
  };
}

// Text chips and emoji that fall one by one, bounce and roll as rigid bodies and pile up on the floor.
export default async function drop({ canvas, w, h, ss, args, lib }) {
  const options = painted({ ...defaults, ...args });
  const { font, floor, walls, bounce, shadow } = options;
  const Matter = await lib("matter");
  const context = canvas.getContext("2d");
  const typeface = (size) => `800 ${size}px ${font}`;
  const items = Array.isArray(options.items) ? options.items : [];
  for (const item of items) {
    const text = typeof item === "string" ? item : item?.text;
    if (typeof text === "string") await document.fonts.load(typeface(item.size ?? options.size ?? 0.06 * w), text);
  }
  await document.fonts.ready;
  const list = chips(options, w, (text, size) => {
    context.font = typeface(size);
    return context.measureText(text).width;
  });
  const world = simulation(Matter, list, { w, h, floor, walls, bounce });

  return (time) => {
    const bodies = world(time);
    context.setTransform(1, 0, 0, 1, 0, 0);
    context.clearRect(0, 0, canvas.width, canvas.height);
    bodies.forEach((body, index) => {
      const chip = list[index];
      context.setTransform(ss, 0, 0, ss, 0, 0);
      context.translate(body.position.x, body.position.y);
      context.rotate(body.angle);
      if (shadow) {
        context.shadowColor = "rgba(0,20,60,0.22)";
        context.shadowBlur = 0.3 * chip.height * ss;
        context.shadowOffsetX = 0;
        context.shadowOffsetY = 0.12 * chip.height * ss;
      }
      context.beginPath();
      if (chip.shape === "circle") context.arc(0, 0, chip.height / 2, 0, Math.PI * 2);
      else context.roundRect(-chip.width / 2, -chip.height / 2, chip.width, chip.height, chip.shape === "pill" ? chip.height / 2 : 0.18 * chip.height);
      context.fillStyle = chip.color;
      context.fill();
      context.shadowColor = "transparent";
      context.fillStyle = chip.ink;
      context.font = typeface(chip.size);
      context.textAlign = "center";
      context.textBaseline = "middle";
      context.fillText(chip.text, 0, 0.06 * chip.size);
    });
  };
}
