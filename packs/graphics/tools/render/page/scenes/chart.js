import { color as themed } from "../common/color.js";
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
  font: FONT,
};

const TYPES = ["bar", "line"];
const AXIS = "#E5E8EB";
const SVG = "http://www.w3.org/2000/svg";

export function fontSize(w, h) {
  return Math.max(22, Math.min(w, h) * 0.034);
}

// The plot area: the value axis runs from `bottom` (0) up to `top` (the axis' maximum), between `left` and `right`.
export function plotArea({ w, h, pad, values, labels }) {
  const size = fontSize(w, h);
  return { top: pad + (values ? 1.6 * size : 0), bottom: h - pad - (labels ? 1.9 * size : 0), left: pad, right: w - pad };
}

// The growth of bar `index` of `count` from 0 to 1: each bar starts when the one before it is about half grown.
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
      throw new Error(`data[${index}]: expected a number or {"label", "value"} with a number value, found ${JSON.stringify(entry)}`);
    }
    return { label: String(point.label ?? index + 1), value: point.value };
  });
}

function node(tag, attributes = {}, parent = null) {
  const element = document.createElementNS(SVG, tag);
  for (const [name, value] of Object.entries(attributes)) element.setAttribute(name, String(value));
  if (parent) parent.appendChild(element);
  return element;
}

// A bar or line chart that draws itself, its value labels counting up with it.
export default async function chart({ root, w, h, args, lib }) {
  const settings = { ...defaults, ...args };
  for (const key of ["color", "muted", "text"]) settings[key] = themed(settings[key], key);
  const { type, data, at, dur, color, muted, highlight, unit, decimals, values, labels, text, radius, pad, max, font } = settings;
  if (!TYPES.includes(type)) throw new Error(`type: expected one of ${TYPES.join(", ")}, found ${JSON.stringify(type)}`);
  const series = points(data);
  const count = series.length;
  if (highlight !== null && !(Number.isInteger(highlight) && highlight >= 0 && highlight < count)) {
    throw new Error(`highlight: expected a whole number from 0 to ${count - 1}, found ${JSON.stringify(highlight)}`);
  }
  if (max !== null && !(typeof max === "number" && max > 0)) throw new Error(`max: expected a number above 0, found ${JSON.stringify(max)}`);
  if (!Number.isInteger(decimals) || decimals < 0) throw new Error(`decimals: expected a whole number of 0 or more, found ${JSON.stringify(decimals)}`);
  if (!(dur > 0)) throw new Error(`dur: expected a number above 0, found ${JSON.stringify(dur)}`);

  const d3 = await lib("d3");
  const size = fontSize(w, h);
  const { top, bottom, left, right } = plotArea({ w, h, pad, values, labels });
  const largest = Math.max(...series.map((point) => point.value));
  const y = d3.scaleLinear().domain([0, max ?? (largest > 0 ? largest * 1.15 : 1)]).range([bottom, top]);
  const format = d3.format(`,.${decimals}f`);
  const written = (value) => format(value) + unit;
  const tint = (index) => (highlight === null || index === highlight ? color : muted);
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
        fill: stressed(index) ? color : text,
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
}
