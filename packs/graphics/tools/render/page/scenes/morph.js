import { channels } from "../common/color.js";
import { backOutWith, clamp, ease } from "../common/ease.js";
import { absolute, pairs, between, pathString, shapePath } from "../common/outline.js";
import { FONT } from "../common/text.js";

export const kind = "canvas";
export const quality = { supersample: 1, blur: 3 };
export const defaults = {
  icons: ["bell", "check", "heart"],
  at: 0.1,
  hold: 0.7,
  morph: 0.55,
  size: 0.5,
  color: "#3182F6",
  stroke: 2,
  badge: null,
  label: "#191F28",
  font: FONT,
  draw: true,
};

const BADGE = "#E8F3FF";
const SHAPES = "path, circle, ellipse, rect, line, polyline, polygon";
const DRAWING = 0.6;
const LEAST_POINTS = 96;
const backOut = backOutWith(1.70158);

function colour(name, value) {
  if (typeof value !== "string" || !CSS.supports("color", value)) throw new Error(`${name}: ${JSON.stringify(value)} is not a colour`);
  return value;
}

function entry(value, index, color) {
  const where = `icons[${index}]`;
  if (typeof value === "string") return { name: value, label: null, color };
  if (!value || typeof value !== "object" || Array.isArray(value) || typeof value.icon !== "string") {
    throw new Error(`${where}: expected an icon name or {"icon", "label", "color"}, found ${JSON.stringify(value)}`);
  }
  for (const key of Object.keys(value)) {
    if (!["icon", "label", "color"].includes(key)) throw new Error(`${where}: unknown key ${JSON.stringify(key)}`);
  }
  if (value.label !== undefined && typeof value.label !== "string") throw new Error(`${where}.label: expected a string`);
  return { name: value.icon, label: value.label ?? null, color: value.color === undefined ? color : colour(`${where}.color`, value.color) };
}

// The lengths along `subpath` at which each of its commands ends, measured by the browser.
function ends(subpath, measure) {
  return subpath.map((_, index) => {
    if (index === 0) return 0;
    measure.setAttribute("d", pathString(subpath.slice(0, index + 1)));
    return measure.getTotalLength();
  });
}

// `count` points along a subpath whose commands end at `lengths`, every corner among them and the rest spread by
// length over its segments.
function sample(subpath, lengths, count, measure) {
  const total = lengths.at(-1);
  const start = subpath[0].values;
  if (total === 0) return Array.from({ length: count }, () => [start[0], start[1]]);
  const segments = lengths.slice(1).map((length, index) => length - lengths[index]);
  const shares = segments.map((length) => (length > 0 ? 1 : 0));
  let left = count - 1 - shares.reduce((sum, share) => sum + share, 0);
  const exact = segments.map((length) => (length / total) * left);
  exact.forEach((value, index) => {
    shares[index] += Math.floor(value);
  });
  left -= exact.reduce((sum, value) => sum + Math.floor(value), 0);
  const order = exact.map((value, index) => [value - Math.floor(value), index]).sort((a, b) => b[0] - a[0] || a[1] - b[1]);
  for (let index = 0; index < left; index++) shares[order[index][1]]++;
  measure.setAttribute("d", pathString(subpath));
  const points = [];
  segments.forEach((length, index) => {
    for (let step = 0; step < shares[index]; step++) {
      const point = measure.getPointAtLength(lengths[index] + (length * step) / shares[index]);
      points.push([point.x, point.y]);
    }
  });
  const closed = subpath.at(-1).command === "Z";
  const last = closed ? points[0] : measure.getPointAtLength(total);
  points.push(closed ? [last[0], last[1]] : [last.x, last.y]);
  return points;
}

// Line icons that change one into the next: each is drawn as a stroke over a round badge, with a caption under it,
// and each change turns the strokes of one icon into those of the next.
export default async function morph({ canvas, w, h, ss, args, icon }) {
  const { icons, at, hold, morph: span, size, color, stroke, label, font, draw } = { ...defaults, ...args };
  const badge = args.badge ?? BADGE;
  if (!Array.isArray(icons) || icons.length === 0) throw new Error("icons: expected a list of at least one icon");
  if (badge !== false) colour("badge", badge);
  colour("color", color);
  colour("label", label);
  if (!(span > 0)) throw new Error(`morph: expected seconds above 0, found ${span}`);
  if (!(hold >= 0)) throw new Error(`hold: expected seconds from 0, found ${hold}`);
  if (!(size > 0)) throw new Error(`size: expected a share of the frame above 0, found ${size}`);
  if (!(stroke > 0)) throw new Error(`stroke: expected a width above 0, found ${stroke}`);
  const entries = icons.map((value, index) => entry(value, index, color));

  const measure = document.createElementNS("http://www.w3.org/2000/svg", "path");
  const outlines = [];
  for (const item of entries) {
    const svg = new DOMParser().parseFromString(await icon(item.name), "image/svg+xml");
    const subpaths = [...svg.querySelectorAll(SHAPES)].flatMap((element) => absolute(shapePath(element)));
    if (subpaths.length === 0) throw new Error(`the icon "${item.name}" draws nothing`);
    outlines.push(subpaths.map((subpath) => ({ subpath, lengths: ends(subpath, measure) })));
  }
  const count = Math.max(LEAST_POINTS, ...outlines.flat().map(({ lengths }) => lengths.length));
  const shapes = outlines.map((outline) => ({
    path: new Path2D(outline.map(({ subpath }) => pathString(subpath)).join(" ")),
    parts: outline.map(({ subpath, lengths }) => ({ path: new Path2D(pathString(subpath)), length: lengths.at(-1) })),
    sampled: outline.map(({ subpath, lengths }) => ({
      points: sample(subpath, lengths, count, measure),
      closed: subpath.at(-1).command === "Z",
    })),
  }));
  const moves = shapes.slice(1).map((shape, index) => pairs(shapes[index].sampled, shape.sampled));

  const context = canvas.getContext("2d");
  const rgba = entries.map((item) => channels(context, item.color));
  const starts = entries.slice(1).map((_, index) => at + (draw ? DRAWING : 0) + hold + index * (span + hold));
  const px = Math.min(w, h) * size;
  const box = badge === false ? px : 1.5 * px;
  const captioned = entries.some((item) => item.label !== null);
  const fontSize = 0.2 * px;
  const gap = 0.14 * px;
  const line = 1.2 * fontSize;
  const top = (h - box - (captioned ? gap + line : 0)) / 2;
  const centre = [w / 2, top + box / 2];

  function mixed(from, to, k) {
    const value = rgba[from].map((channel, index) => channel + (rgba[to][index] - channel) * k);
    return `rgba(${value[0]}, ${value[1]}, ${value[2]}, ${value[3]})`;
  }

  function strokes(time) {
    const changing = starts.findIndex((start) => time >= start && time < start + span);
    if (changing >= 0) {
      const k = ease("expoInOut", (time - starts[changing]) / span);
      context.strokeStyle = mixed(changing, changing + 1, k);
      for (const pair of moves[changing]) {
        const points = between(pair, k);
        context.beginPath();
        context.moveTo(points[0][0], points[0][1]);
        for (let index = 1; index < points.length; index++) context.lineTo(points[index][0], points[index][1]);
        if (pair.closed) context.closePath();
        context.stroke();
      }
      return;
    }
    const shown = starts.filter((start) => time >= start + span).length;
    context.strokeStyle = entries[shown].color;
    const drawn = draw && shown === 0 ? ease("inOut", (time - at) / DRAWING) : 1;
    if (drawn >= 1) {
      context.stroke(shapes[shown].path);
      return;
    }
    for (const part of shapes[shown].parts) {
      if (drawn * part.length <= 0) continue;
      context.setLineDash([drawn * part.length, part.length + 1]);
      context.stroke(part.path);
    }
    context.setLineDash([]);
  }

  function caption(time) {
    const shown = starts.filter((start) => time >= start + span / 2).length;
    const text = entries[shown].label;
    if (text === null || text === "") return;
    const since = time - (shown === 0 ? at : starts[shown - 1] + span / 2);
    context.globalAlpha = clamp(since / 0.25);
    context.fillStyle = label;
    context.font = `700 ${fontSize}px ${font}`;
    context.letterSpacing = `${-0.02 * fontSize}px`;
    context.textAlign = "center";
    context.textBaseline = "middle";
    const rise = 20 * (1 - ease("expoOut", since / 0.4));
    context.fillText(text, w / 2 - 0.01 * fontSize, top + box + gap + line / 2 + rise);
    context.globalAlpha = 1;
  }

  return (time) => {
    context.setTransform(1, 0, 0, 1, 0, 0);
    context.clearRect(0, 0, canvas.width, canvas.height);
    if (time < at) return;
    context.setTransform(ss, 0, 0, ss, 0, 0);
    const grown = 0.9 + 0.1 * clamp((time - at) / 0.4);
    context.save();
    context.translate(centre[0], centre[1]);
    context.scale(grown, grown);
    if (badge !== false) {
      let scale = draw ? backOut(clamp((time - at) / 0.5)) : 1;
      for (const start of starts) {
        if (time >= start) scale *= 1 + 0.12 * Math.sin(Math.min(1, (time - start) / (1.2 * span)) * Math.PI);
      }
      context.fillStyle = badge;
      context.beginPath();
      context.arc(0, 0, Math.max(0, (box / 2) * scale), 0, Math.PI * 2);
      context.fill();
    }
    context.scale(px / 24, px / 24);
    context.translate(-12, -12);
    context.lineWidth = stroke;
    context.lineCap = "round";
    context.lineJoin = "round";
    strokes(time);
    context.restore();
    if (captioned) caption(time);
  };
}
