import { channels, color as themed } from "../common/color.js";
import { clamp, curves } from "../common/ease.js";
import { FONT } from "../common/text.js";

export const kind = "dom";
export const quality = { supersample: 1, blur: 1 };
export const defaults = {
  type: "bar",
  data: [42, 58, 51, 73, 66, 94],
  at: 0.2,
  dur: 1.4,
  color: "#3182F6",
  muted: "#D1D6DB",
  highlight: null,
  unit: "",
  decimals: 0,
  values: true,
  labels: true,
  text: "#4E5968",
  radius: 14,
  pad: 80,
  max: null,
  thickness: 0.28,
  font: FONT,
};

const TYPES = ["bar", "line", "donut"];
const AXIS = "#E5E8EB";
const SVG = "http://www.w3.org/2000/svg";
// The gap between two pieces of a donut, a share of the turn.
const GAP = 0.012;
// The share of the turn over which a donut's legend row fades in from its segment's start.
const FADE = 0.04;

export function fontSize(w, h) {
  return Math.max(22, Math.min(w, h) * 0.034);
}

// The plot area: the value axis runs from `bottom` (0) up to `top` (the axis' maximum), between `left` and `right`.
export function plotArea({ w, h, pad, values, labels }) {
  const size = fontSize(w, h);
  return { top: pad + (values ? 1.6 * size : 0), bottom: h - pad - (labels ? 1.9 * size : 0), left: pad, right: w - pad };
}

// The growth of bar `index` of `count` from 0 to 1: each bar starts when the one before it is about four fifths grown.
export function barProgress(time, index, count, at, dur) {
  const share = dur / count;
  return curves.expoOut(clamp((time - at - index * share * 0.55) / (share * 2.2)));
}

// The drawn share of the line's length.
export function lineProgress(time, at, dur) {
  return curves.inOut(clamp((time - at) / dur));
}

// A bar from `bottom` up to `top`, its two upper corners rounded by `radius`.
export function barPath(left, top, width, bottom, radius) {
  const right = left + width;
  return `M${left},${bottom}V${top + radius}Q${left},${top} ${left + radius},${top}H${right - radius}Q${right},${top} ${right},${top + radius}V${bottom}Z`;
}

function points(data) {
  if (!Array.isArray(data) || data.length === 0) throw new Error("data: expected a list of at least one value");
  return data.map((entry, index) => {
    const point = typeof entry === "number" ? { label: String(index + 1), value: entry } : entry;
    if (!point || typeof point !== "object" || typeof point.value !== "number" || !Number.isFinite(point.value)) {
      throw new Error(`data[${index}]: expected a number or {"label", "value", "color"} with a number value, found ${JSON.stringify(entry)}`);
    }
    const color = point.color === undefined ? null : themed(point.color, `data[${index}].color`);
    return { label: String(point.label ?? index + 1), value: point.value, color };
  });
}

function node(tag, attributes = {}, parent = null) {
  const element = document.createElementNS(SVG, tag);
  for (const [name, value] of Object.entries(attributes)) element.setAttribute(name, String(value));
  if (parent) parent.appendChild(element);
  return element;
}

// Whether `value` reaches `target` within a relative 1e-9 of it, so values written to add up to a `max` reach it
// whatever the rounding of their sum.
export function reaches(value, target) {
  return value >= target - 1e-9 * target;
}

// The pieces of a donut of `values` whose full turn is `turn`, each [from, to] as shares of the turn clockwise from 12
// o'clock: the segment of each value in order, and the track, the rest of the turn, or null where the values fill it.
export function donutPieces(values, turn) {
  let before = 0;
  const segments = values.map((value) => {
    const from = before;
    before += value;
    return [from / turn, before / turn];
  });
  return { segments, track: reaches(before, turn) ? null : [before / turn, 1] };
}

// The share of the turn a piece from `from` to `to` gives up at each end, so pieces stand apart and a small one still
// shows.
function gapOf(from, to) {
  return Math.min(GAP / 2, (to - from) / 4);
}

// `from` mixed toward `to` by `share`, each [red, green, blue, alpha], as a CSS colour.
function mixed(from, to, share) {
  const [red, green, blue, alpha] = from.map((value, index) => value + (to[index] - value) * share);
  return `rgba(${red}, ${green}, ${blue}, ${alpha})`;
}

// A bar, line or donut chart that draws itself, its values counting up with it.
export default async function chart({ root, w, h, args, lib }) {
  const settings = { ...defaults, ...args };
  for (const key of ["color", "muted", "text"]) settings[key] = themed(settings[key], key);
  const { type, data, at, dur, color, muted, highlight, unit, decimals, values, labels, text, radius, pad, max, thickness, font } = settings;
  if (!TYPES.includes(type)) throw new Error(`type: expected one of ${TYPES.join(", ")}, found ${JSON.stringify(type)}`);
  const series = points(data);
  const count = series.length;
  const sum = series.reduce((total, point) => total + point.value, 0);
  if (highlight !== null && !(Number.isInteger(highlight) && highlight >= 0 && highlight < count)) {
    throw new Error(`highlight: expected a whole number from 0 to ${count - 1}, found ${JSON.stringify(highlight)}`);
  }
  if (max !== null && !(typeof max === "number" && max > 0)) throw new Error(`max: expected a number above 0, found ${JSON.stringify(max)}`);
  if (!Number.isInteger(decimals) || decimals < 0) throw new Error(`decimals: expected a whole number of 0 or more, found ${JSON.stringify(decimals)}`);
  if (!(dur > 0)) throw new Error(`dur: expected a number above 0, found ${JSON.stringify(dur)}`);
  if (typeof thickness !== "number" || !(thickness > 0 && thickness <= 1)) {
    throw new Error(`thickness: expected a number above 0 and up to 1, found ${JSON.stringify(thickness)}`);
  }
  if (type === "donut") {
    series.forEach((point, index) => {
      if (point.value < 0) throw new Error(`data[${index}].value: expected a number of 0 or more, found ${JSON.stringify(point.value)}`);
    });
    if (max !== null && !reaches(max, sum)) {
      throw new Error(`max: expected at least the sum of the values, ${+sum.toPrecision(12)}, found ${JSON.stringify(max)}`);
    }
  }

  const d3 = await lib("d3");
  const size = fontSize(w, h);
  const { top, bottom, left, right } = plotArea({ w, h, pad, values, labels });
  const largest = Math.max(...series.map((point) => point.value));
  const y = d3.scaleLinear().domain([0, max ?? (largest > 0 ? largest * 1.15 : 1)]).range([bottom, top]);
  const format = d3.format(`,.${decimals}f`);
  const written = (value) => format(value) + unit;
  const tint = (index) => (highlight !== null && index !== highlight ? muted : (series[index].color ?? color));
  const stressed = (index) => index === highlight;

  const svg = node("svg", { width: w, height: h, viewBox: `0 0 ${w} ${h}` });
  svg.style.display = "block";
  svg.style.fontFamily = font;
  root.appendChild(svg);

  function valueText(index, parent) {
    return node(
      "text",
      {
        "text-anchor": "middle",
        "font-size": stressed(index) ? 1.25 * size : size,
        "font-weight": stressed(index) ? 800 : 700,
        fill: stressed(index) ? tint(index) : text,
      },
      parent,
    );
  }

  function labelRow(xOf) {
    if (!labels) return;
    series.forEach((point, index) => {
      const label = node("text", { x: xOf(index), y: bottom + 1.45 * size, "text-anchor": "middle", "font-size": 0.9 * size, "font-weight": 600, fill: text }, svg);
      label.textContent = point.label;
    });
  }

  if (type === "donut") return donut();

  const axis = () => node("line", { x1: left, x2: right, y1: bottom, y2: bottom, stroke: AXIS, "stroke-width": 3, "stroke-linecap": "round" }, svg);

  if (type === "bar") {
    const x = d3.scaleBand().domain(d3.range(count)).range([left, right]).paddingInner(0.32).paddingOuter(0.16);
    const width = x.bandwidth();
    const bars = series.map((point, index) => ({
      point,
      index,
      shape: node("path", { fill: tint(index) }, svg),
      label: values ? valueText(index, svg) : null,
    }));
    axis();
    labelRow((index) => x(index) + width / 2);

    return (time) => {
      for (const { point, index, shape, label } of bars) {
        const k = barProgress(time, index, count, at, dur);
        const shown = point.value * k;
        const height = bottom - y(shown);
        const barTop = bottom - height;
        if (height > 0.5) shape.setAttribute("d", barPath(x(index), barTop, width, bottom, Math.min(radius, width / 2, height)));
        else shape.setAttribute("d", "");
        if (!label) continue;
        label.setAttribute("x", x(index) + width / 2);
        label.setAttribute("y", Math.min(barTop, bottom) - 0.55 * size);
        label.setAttribute("opacity", k > 0.02 ? clamp(3 * k) : 0);
        label.textContent = written(shown);
      }
    };
  }

  const x = d3.scalePoint().domain(d3.range(count)).range([left + 30, right - 30]);
  const coordinates = series.map((point, index) => [x(index), y(point.value)]);
  const defs = node("defs", {}, svg);
  const gradient = node("linearGradient", { id: "chart-fill", x1: 0, y1: 0, x2: 0, y2: 1 }, defs);
  node("stop", { offset: 0, "stop-color": color, "stop-opacity": 0.28 }, gradient);
  node("stop", { offset: 1, "stop-color": color, "stop-opacity": 0 }, gradient);
  const reveal = node("rect", { x: 0, y: 0, height: h, width: 0 }, node("clipPath", { id: "chart-reveal" }, defs));
  const area = d3.area().curve(d3.curveMonotoneX).y0(bottom);
  node("path", { d: area(coordinates), fill: "url(#chart-fill)", "clip-path": "url(#chart-reveal)" }, svg);
  axis();
  const curve = d3.line().curve(d3.curveMonotoneX);
  const stroke = node("path", { d: curve(coordinates), fill: "none", stroke: color, "stroke-width": 8, "stroke-linecap": "round", "stroke-linejoin": "round" }, svg);
  const length = stroke.getTotalLength();
  stroke.setAttribute("stroke-dasharray", `${length} ${length}`);
  const dots = series.map((point, index) => {
    const [cx, cy] = coordinates[index];
    const group = node("g", {}, svg);
    node("circle", { r: stressed(index) ? 13 : 10, fill: "#FFFFFF", stroke: tint(index), "stroke-width": 6 }, group);
    const label = values ? valueText(index, svg) : null;
    if (label) {
      label.setAttribute("x", cx);
      label.setAttribute("y", cy - 0.9 * size);
      label.textContent = written(point.value);
    }
    return { cx, cy, group, label };
  });
  labelRow((index) => x(index));

  return (time) => {
    const k = lineProgress(time, at, dur);
    const head = stroke.getPointAtLength(length * k).x;
    stroke.setAttribute("stroke-dashoffset", length * (1 - k));
    stroke.setAttribute("visibility", k > 0 ? "visible" : "hidden");
    reveal.setAttribute("width", Math.max(0, head));
    // The line ends on the last dot, so for the dots the head keeps going at the line's mean speed once it is drawn.
    const reach = head + (Math.max(0, time - at - dur) * (right - left - 60)) / dur;
    for (const { cx, cy, group, label } of dots) {
      group.setAttribute("transform", `translate(${cx},${cy}) scale(${curves.backOut(clamp((reach - cx) / 60))})`);
      if (label) label.setAttribute("opacity", clamp((reach - cx) / 80));
    }
  };

  // The ring and its legend: the legend right of the ring in a landscape picture and under it in a portrait one, the
  // two centred together inside the padding.
  function donut() {
    const turn = max ?? (sum > 0 ? sum : 1);
    const { segments, track } = donutPieces(series.map((point) => point.value), turn);
    const lone = count === 1;
    const swatch = document.createElement("canvas").getContext("2d");
    const [first, last] = [channels(swatch, color), channels(swatch, muted)];
    const paints = series.map((point, index) => (highlight === null ? (point.color ?? mixed(first, last, index / count)) : tint(index)));

    const legend = node("g", {}, svg);
    const rows = labels
      ? series.map((point, index) => {
          const row = node("g", {}, legend);
          const y = index * 1.8 * size;
          node("circle", { cx: 0.45 * size, cy: y - 0.34 * size, r: 0.42 * size, fill: paints[index] }, row);
          const line = node("text", { x: 1.4 * size, y, "font-size": size, fill: text }, row);
          node("tspan", { "font-weight": 600 }, line).textContent = point.label;
          if (values) node("tspan", { dx: 0.5 * size, "font-weight": 800 }, line).textContent = written(point.value);
          return row;
        })
      : [];
    const box = labels ? legend.getBBox() : { x: 0, y: 0, width: 0, height: 0 };
    const space = 2 * size;
    const [width, height] = [w - 2 * pad, h - 2 * pad];
    let diameter;
    let cx = w / 2;
    let cy = h / 2;
    if (!labels) {
      diameter = Math.min(width, height);
    } else if (w >= h) {
      diameter = Math.max(1, Math.min(height, width - space - box.width));
      const left = pad + (width - diameter - space - box.width) / 2;
      cx = left + diameter / 2;
      legend.setAttribute("transform", `translate(${left + diameter + space - box.x},${h / 2 - box.y - box.height / 2})`);
    } else {
      diameter = Math.max(1, Math.min(width, height - space - box.height));
      const top = pad + (height - diameter - space - box.height) / 2;
      cy = top + diameter / 2;
      legend.setAttribute("transform", `translate(${w / 2 - box.x - box.width / 2},${top + diameter + space - box.y})`);
    }
    const outer = diameter / 2;
    const ring = { cx, cy, r: outer * (1 - thickness / 2), fill: "none", "stroke-width": outer * thickness, pathLength: 1, transform: `rotate(-90 ${cx} ${cy})` };
    // An arc from `from` to `to`, shares of the turn, or nothing where it is not longer than 0.
    const arc = (element, from, to) => {
      const length = to - from;
      element.setAttribute("visibility", length > 0 ? "visible" : "hidden");
      element.setAttribute("stroke-dasharray", `${Math.max(0, length)} 2`);
      element.setAttribute("stroke-dashoffset", -from);
    };
    // A lone segment and the track meet with no gap.
    const gapFor = lone ? () => 0 : gapOf;
    if (track) arc(node("circle", { ...ring, stroke: AXIS }, svg), track[0] + gapFor(...track), track[1] - gapFor(...track));
    const arcs = segments.map((_, index) => node("circle", { ...ring, stroke: paints[index], "stroke-linecap": lone ? "round" : "butt" }, svg));
    const centre = values
      ? node("text", {
          x: cx,
          y: cy,
          "text-anchor": "middle",
          "dominant-baseline": "central",
          "font-size": Math.max(size, 0.42 * outer * (1 - thickness)),
          "font-weight": 800,
          fill: highlight === null ? text : paints[highlight],
        }, svg)
      : null;
    const drawnOf = (index, drawn) => clamp(drawn - segments[index][0] * turn, 0, series[index].value);

    return (time) => {
      const k = lineProgress(time, at, dur);
      const reach = sum / turn;
      const head = k * reach;
      segments.forEach(([from, to], index) => {
        const gap = gapFor(from, to);
        arc(arcs[index], from + gap, Math.min(to - gap, head));
        const whole = Math.min(from + FADE, reach);
        if (rows[index]) rows[index].setAttribute("opacity", k === 0 ? 0 : head >= whole ? 1 : clamp((head - from) / (whole - from)));
      });
      if (centre) centre.textContent = written(highlight === null ? k * sum : drawnOf(highlight, k * sum));
    };
  }
}
