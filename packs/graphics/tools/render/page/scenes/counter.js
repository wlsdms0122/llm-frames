import { color as themed } from "../common/color.js";
import { clamp, curves, ease } from "../common/ease.js";
import { FONT } from "../common/text.js";

export const kind = "dom";
export const quality = { supersample: 1, blur: 1 };
export const defaults = {
  from: 0,
  to: 1234567,
  at: 0.2,
  dur: 1.6,
  ease: "expoOut",
  prefix: "",
  unit: "",
  label: "",
  decimals: 0,
  comma: true,
  size: 160,
  color: "#191F28",
  accent: "#3182F6",
  labelColor: "#6B7684",
  align: "center",
  bump: true,
  enter: true,
  font: FONT,
};

const ALIGNS = { left: "flex-start", center: "center", right: "flex-end" };
const MARGIN = 40;
const ROW = 1.08;

export function counted(time, { from, to, at, dur, ease: curve }) {
  return from + (to - from) * ease(curve, (time - at) / dur);
}

// The odometer position, in cells, of the strip at `place` (0 is the lowest place) for `scaled` = |value| in units
// of the last decimal: the place's digit, plus the part of a step it has rolled while the places below run 9 to 0.
export function columnPosition(scaled, place) {
  const unit = 10 ** place;
  const digit = Math.floor(scaled / unit) % 10;
  const lower = scaled - Math.floor(scaled / unit) * unit;
  return digit + clamp(lower - (unit - 1));
}

// Whether the column at `place` is shown: always from the ones place down, above it only while it holds or rolls
// towards a digit of the value.
export function columnShown(scaled, place, decimals) {
  return place <= decimals || scaled > 10 ** place - 1;
}

// The scale of the box as the number lands: 1.06 at its largest, 1/12 s after 0.85 of the roll.
export function landing(time, at, dur) {
  const x = Math.max(0, time - at - 0.85 * dur);
  return 1 + 0.06 * 12 * x * Math.exp(1 - 12 * x);
}

// How far the box has come in, from 0 to 1 over the first 0.4 s.
export function entrance(time) {
  return curves.expoOut(clamp(time / 0.4));
}

function element(tag, style, text) {
  const node = document.createElement(tag);
  Object.assign(node.style, style);
  if (text !== undefined) node.textContent = text;
  return node;
}

// A number whose digits roll like an odometer to their value, with an optional prefix, unit and label.
export default async function counter({ root, args }) {
  const settings = { ...defaults, ...args };
  for (const key of ["color", "accent", "labelColor"]) settings[key] = themed(settings[key], key);
  const { from, to, at, dur, prefix, unit, label, decimals, comma, size, color, accent, labelColor, align, bump, enter, font } = settings;
  if (!(align in ALIGNS)) throw new Error(`align: expected one of ${Object.keys(ALIGNS).join(", ")}, found ${JSON.stringify(align)}`);
  if (!(settings.ease in curves)) throw new Error(`ease: no curve is named ${JSON.stringify(settings.ease)}`);
  if (!Number.isInteger(decimals) || decimals < 0) throw new Error(`decimals: expected a whole number of 0 or more, found ${JSON.stringify(decimals)}`);
  if (!(dur > 0)) throw new Error(`dur: expected a number above 0, found ${JSON.stringify(dur)}`);
  if (!(size > 0)) throw new Error(`size: expected a number above 0, found ${JSON.stringify(size)}`);

  const frame = element("div", {
    position: "absolute",
    inset: "0",
    boxSizing: "border-box",
    padding: `${MARGIN}px`,
    display: "flex",
    flexDirection: "column",
    justifyContent: "center",
    alignItems: ALIGNS[align],
    fontFamily: font,
    whiteSpace: "nowrap",
  });
  const box = element("div", {
    display: "flex",
    flexDirection: "column",
    alignItems: ALIGNS[align],
    transformOrigin: `${align} center`,
  });
  if (label) {
    box.appendChild(
      element("div", { fontSize: `${0.32 * size}px`, fontWeight: "600", marginBottom: `${0.08 * size}px`, color: labelColor }, label),
    );
  }
  const line = element("div", {
    display: "flex",
    alignItems: "baseline",
    fontSize: `${size}px`,
    fontWeight: "800",
    letterSpacing: "-0.02em",
    fontVariantNumeric: "tabular-nums",
    lineHeight: `${ROW}em`,
    color,
  });
  if (prefix) line.appendChild(element("span", { color: accent, whiteSpace: "pre" }, prefix));
  const sign = line.appendChild(element("span", {}, "−"));

  // One place more than the larger end needs, for a curve that overshoots.
  const largest = Math.floor(Math.max(Math.abs(from), Math.abs(to)) * 10 ** decimals);
  const places = Math.max(decimals + 1, String(largest).length + 1);
  const columns = [];
  for (let place = places - 1; place >= 0; place--) {
    const cell = line.appendChild(element("span", { display: "inline-block", position: "relative", clipPath: "inset(-0.05em 0)" }));
    cell.appendChild(element("span", { visibility: "hidden" }, "0"));
    const strip = cell.appendChild(element("span", { position: "absolute", left: "0", right: "0", top: "0", display: "flex", flexDirection: "column", alignItems: "center" }));
    for (const digit of [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 0]) strip.appendChild(element("span", { height: `${ROW}em` }, String(digit)));
    const whole = place - decimals;
    const separator = comma && whole > 0 && whole % 3 === 0 ? line.appendChild(element("span", {}, ",")) : null;
    if (place === decimals && decimals > 0) line.appendChild(element("span", {}, "."));
    columns.push({ place, cell, strip, separator });
  }
  if (unit) line.appendChild(element("span", { color: accent, fontSize: "0.6em", fontWeight: "700", marginLeft: "0.08em", whiteSpace: "pre" }, unit));
  box.appendChild(line);
  frame.appendChild(box);
  root.appendChild(frame);

  return (time) => {
    const value = counted(time, settings);
    const scaled = Math.abs(value) * 10 ** decimals;
    sign.style.display = value < 0 ? "" : "none";
    for (const { place, cell, strip, separator } of columns) {
      const shown = columnShown(scaled, place, decimals);
      cell.style.display = shown ? "inline-block" : "none";
      if (separator) separator.style.display = shown ? "" : "none";
      strip.style.transform = `translateY(${-columnPosition(scaled, place) * ROW}em)`;
    }
    const rise = enter ? entrance(time) : 1;
    const scale = bump ? landing(time, at, dur) : 1;
    box.style.opacity = String(rise);
    box.style.transform = `translateY(${(1 - rise) * size * 0.5}px) scale(${scale})`;
  };
}
