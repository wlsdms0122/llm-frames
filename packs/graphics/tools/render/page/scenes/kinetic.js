import { color as themed } from "../common/color.js";
import { backOutWith, bounceOut, clamp, curves, ease, quartOut } from "../common/ease.js";
import { between, seeded } from "../common/random.js";
import { FONT, emphasis } from "../common/text.js";

export const kind = "dom";
export const quality = { supersample: 1, blur: 3 };
export const defaults = {
  lines: ["**Motion** graphics", "drawn frame by frame"],
  preset: "rise",
  start: 0.15,
  gap: 0.18,
  pace: 1,
  exit: true,
  size: 120,
  weight: 800,
  font: FONT,
  color: "#191F28",
  accent: "#3182F6",
  marker: "#FFE066",
  align: "center",
  valign: "middle",
  pad: 80,
  leading: 1.18,
  tracking: -0.025,
  shadow: null,
};

// How each preset brings its units in: `length` and `stagger` in seconds before `pace`, `origin` the transform origin.
// A masked preset clips each line to its line box.
export const PRESETS = {
  rise: { unit: "char", length: 0.9, curve: curves.expoOut, stagger: 0.024, mask: true },
  slam: { unit: "word", length: 0.55, curve: curves.expoOut, stagger: 0.11, origin: "50% 60%" },
  pop: { unit: "char", length: 0.6, curve: backOutWith(2.4), stagger: 0.03, origin: "50% 80%" },
  blur: { unit: "char", length: 1.1, curve: quartOut, stagger: 0.035, fromCenter: true },
  cascade: { unit: "word", length: 0.8, curve: bounceOut, stagger: 0.09, mask: true },
};

const ALIGN = { left: "left", center: "center", right: "right" };
const VALIGN = { top: "flex-start", middle: "center", bottom: "flex-end" };
const SEED = 1;
const LINE_OVERLAP = 0.45;
const TRACKING = { from: 0.18, length: 1.4 };
const MARKER = { lead: 0.25, each: 0.12, length: 0.55, side: 0.08, lift: 0.06, height: 0.42, radius: 0.08 };
const EXIT = {
  lead: 0.55,
  room: 0.9,
  masked: { length: 0.4, spread: 0.12, curve: curves.expoIn },
  plain: { length: 0.35, spread: 0.15, curve: curves.in },
  marker: { length: 0.3, curve: curves.in },
};

// When each line and unit comes in and goes out, given the number of units of each line. Each span is {start, end}
// in seconds. `exit` is null when the clip leaves no room to go out.
export function schedule(counts, { preset, start, gap, pace, duration, exit, markers = 0 }) {
  const { length, stagger, fromCenter } = PRESETS[preset];
  let at = start;
  const lines = counts.map((count) => {
    const units = Array.from({ length: count }, (_, index) => {
      const delay = (fromCenter ? Math.abs(index - (count - 1) / 2) : index) * stagger * pace;
      return { start: at + delay, end: at + delay + length * pace };
    });
    const line = { start: at, units };
    const whole = (fromCenter ? length + (stagger * count) / 2 : length + stagger * Math.max(0, count - 1)) * pace;
    at += Math.min(whole, LINE_OVERLAP * pace) + gap * pace;
    return line;
  });
  const shown = Math.max(start, ...lines.flatMap((line) => line.units.map((unit) => unit.end)));
  const bars = Array.from({ length: markers }, (_, index) => {
    const begin = shown + (index * MARKER.each - MARKER.lead) * pace;
    return { start: begin, end: begin + MARKER.length * pace };
  });
  let leave = null;
  if (exit && duration > shown + EXIT.room) {
    const { length: span, spread } = PRESETS[preset].mask ? EXIT.masked : EXIT.plain;
    const total = counts.reduce((sum, count) => sum + count, 0);
    const each = total > 1 ? spread / (total - 1) : 0;
    const begin = duration - EXIT.lead;
    let index = 0;
    leave = {
      start: begin,
      lines: counts.map((count) =>
        Array.from({ length: count }, () => {
          const unitStart = begin + each * index++;
          return { start: unitStart, end: unitStart + span };
        }),
      ),
      marker: { start: begin, end: begin + EXIT.marker.length },
    };
  }
  return { lines, shown, markers: bars, exit: leave };
}

// A unit's offset from its place, given how far it has come in and gone out on their curves. `spread` is the unit's
// random draw and `height` its box's height in px.
export function pose(preset, enter, leave, spread, height) {
  const rest = 1 - enter;
  const result = { x: 0, y: 0, rotate: 0, scale: 1, opacity: 1, blur: 0 };
  if (preset === "rise") {
    result.y = 1.15 * height * rest;
    result.rotate = 6 * rest;
  } else if (preset === "slam") {
    result.scale = 2.3 + (1 - 2.3) * enter;
    result.opacity = enter;
    result.blur = 18 * rest;
  } else if (preset === "pop") {
    result.scale = enter;
    result.y = 40 * rest;
    result.opacity = enter;
  } else if (preset === "blur") {
    result.x = spread * rest;
    result.opacity = enter;
    result.blur = 22 * rest;
  } else if (preset === "cascade") {
    result.y = -1.2 * height * rest;
    result.rotate = spread * rest;
  }
  result.opacity = clamp(result.opacity);
  if (PRESETS[preset].mask) {
    result.y -= 1.15 * height * leave;
  } else {
    result.opacity *= 1 - leave;
    result.y -= 24 * leave;
    result.blur += 10 * leave;
  }
  result.blur = Math.max(0, result.blur);
  return result;
}

function spreadOf(preset, random) {
  if (preset === "blur") return between(random, -30, 30);
  if (preset === "cascade") return between(random, -12, 12);
  return 0;
}

function element(parent, style, tag = "div") {
  const node = document.createElement(tag);
  Object.assign(node.style, style);
  parent.appendChild(node);
  return node;
}

function checked(options) {
  const { lines, preset, align, valign } = options;
  if (!(preset in PRESETS)) {
    throw new Error(`preset: expected one of ${Object.keys(PRESETS).join(", ")}, found ${JSON.stringify(preset)}`);
  }
  if (!(align in ALIGN)) throw new Error(`align: expected left, center or right, found ${JSON.stringify(align)}`);
  if (!(valign in VALIGN)) throw new Error(`valign: expected top, middle or bottom, found ${JSON.stringify(valign)}`);
  if (!Array.isArray(lines) || lines.length === 0) throw new Error("lines: expected a list of at least one line");
  return lines.map((line, index) => {
    const given = typeof line === "string" ? { text: line } : line;
    if (!given || typeof given.text !== "string") {
      throw new Error(`lines[${index}]: expected a string or {"text", "size", "color", "weight"}`);
    }
    return {
      text: given.text,
      size: given.size ?? options.size,
      color: given.color === undefined ? options.color : themed(given.color, `lines[${index}].color`),
      weight: given.weight ?? options.weight,
    };
  });
}

// Lines of text split into chars or words. Each line is laid out once as plain text, then every unit is drawn as its
// own element at the place measured there, so shaping, kerning and wrapping are the browser's.
export default async function kinetic({ root, w, h, duration, args }) {
  const options = { ...defaults, ...args };
  for (const key of ["color", "accent", "marker"]) options[key] = themed(options[key], key);
  const { preset, start, gap, pace, exit, font, accent, marker, align, valign, pad, leading, tracking, shadow } = options;
  const lines = checked(options);
  const motion = PRESETS[preset];
  const segmenter = new Intl.Segmenter(undefined, { granularity: "grapheme" });
  const typeface = (line) => ({
    fontFamily: font,
    fontSize: `${line.size}px`,
    fontWeight: String(line.weight),
    lineHeight: `${leading * line.size}px`,
    letterSpacing: `${tracking}em`,
  });

  for (const line of lines) await document.fonts.load(`${line.weight} ${line.size}px ${font}`, line.text);
  await document.fonts.ready;

  const layout = element(root, {
    position: "absolute",
    left: `${pad}px`,
    top: `${pad}px`,
    width: `${w - 2 * pad}px`,
    height: `${h - 2 * pad}px`,
    display: "flex",
    flexDirection: "column",
    justifyContent: VALIGN[valign],
    visibility: "hidden",
  });
  const blocks = lines.map((line) => {
    const block = element(layout, { ...typeface(line), textAlign: ALIGN[align], wordBreak: "keep-all", whiteSpace: "normal" });
    const graphemes = [];
    emphasis(line.text).forEach((run, runIndex) => {
      const node = document.createTextNode(run.text);
      (run.style === "plain" ? block : element(block, {}, "span")).appendChild(node);
      for (const { segment, index } of segmenter.segment(run.text)) {
        graphemes.push({ text: segment, style: run.style, run: runIndex, node, offset: index, space: /^\s+$/u.test(segment) });
      }
    });
    return { line, block, graphemes };
  });

  const frame = root.getBoundingClientRect();
  const range = document.createRange();
  const boxOf = (node, from, to) => {
    range.setStart(node, from);
    range.setEnd(node, to);
    const box = range.getBoundingClientRect();
    return { left: box.left - frame.left, top: box.top - frame.top, right: box.right - frame.left, bottom: box.bottom - frame.top };
  };

  // The rows are the visual lines after wrapping, each a line box of its line.
  const rows = [];
  for (const { line, block, graphemes } of blocks) {
    const height = leading * line.size;
    const top = block.getBoundingClientRect().top - frame.top;
    const first = rows.length;
    let word = -1;
    let afterSpace = true;
    graphemes.forEach((grapheme, index) => {
      grapheme.index = index;
      if (grapheme.space) {
        afterSpace = true;
        return;
      }
      if (afterSpace) word++;
      afterSpace = false;
      grapheme.word = word;
      grapheme.box = boxOf(grapheme.node, grapheme.offset, grapheme.offset + grapheme.text.length);
      const row = first + Math.max(0, Math.floor(((grapheme.box.top + grapheme.box.bottom) / 2 - top) / height));
      while (rows.length <= row) rows.push({ top: top + (rows.length - first) * height, height, line, graphemes: [] });
      grapheme.row = row;
      rows[row].graphemes.push(grapheme);
    });
  }

  // Under blur each row's tracking closes from wide to `tracking`: how far each glyph sits from its place when wide.
  if (preset === "blur") {
    for (const row of rows) {
      if (row.graphemes.length === 0) continue;
      const all = blocks.find((block) => block.line === row.line).graphemes;
      const span = all.slice(row.graphemes[0].index, row.graphemes[row.graphemes.length - 1].index + 1);
      const probe = element(root, {
        ...typeface(row.line),
        position: "absolute",
        left: `${pad}px`,
        top: `${row.top}px`,
        width: `${w - 2 * pad}px`,
        textAlign: ALIGN[align],
        whiteSpace: "nowrap",
        visibility: "hidden",
      });
      const node = document.createTextNode(span.map((grapheme) => grapheme.text).join(""));
      probe.appendChild(node);
      const lefts = () => {
        let offset = 0;
        const result = new Map();
        for (const grapheme of span) {
          if (!grapheme.space) result.set(grapheme, boxOf(node, offset, offset + grapheme.text.length).left);
          offset += grapheme.text.length;
        }
        return result;
      };
      const narrow = lefts();
      probe.style.letterSpacing = `${TRACKING.from}em`;
      const wide = lefts();
      for (const grapheme of row.graphemes) grapheme.shift = wide.get(grapheme) - narrow.get(grapheme);
      probe.remove();
    }
  }

  const stage = element(root, { position: "absolute", left: "0px", top: "0px", width: `${w}px`, height: `${h}px` });
  const markerLayer = element(stage, { position: "absolute", left: "0px", top: "0px" });
  const holders = rows.map((row) =>
    motion.mask
      ? element(stage, { position: "absolute", left: "0px", top: `${row.top}px`, width: `${w}px`, height: `${row.height}px`, overflow: "clip" })
      : stage,
  );

  // The units of each line in order: a char, or a word's graphemes on one row.
  const random = seeded(SEED);
  const units = blocks.map(({ line, graphemes }) => {
    const groups = [];
    for (const grapheme of graphemes) {
      if (grapheme.space) continue;
      const last = groups[groups.length - 1];
      const joins = motion.unit === "word" && last && last[0].word === grapheme.word && last[0].row === grapheme.row;
      if (joins) last.push(grapheme);
      else groups.push([grapheme]);
    }
    return groups.map((group) => {
      const row = rows[group[0].row];
      const offsetTop = motion.mask ? 0 : row.top;
      const node = element(holders[group[0].row], {
        ...typeface(line),
        position: "absolute",
        left: `${group[0].box.left}px`,
        top: `${offsetTop}px`,
        height: `${row.height}px`,
        whiteSpace: "pre",
        color: line.color,
        transformOrigin: motion.origin ?? "50% 50%",
        textShadow: shadow ?? "none",
      });
      let piece = null;
      for (const grapheme of group) {
        if (!piece || piece.style !== grapheme.style) {
          piece = { style: grapheme.style, node: element(node, grapheme.style === "accent" ? { color: accent } : {}, "span") };
        }
        piece.node.textContent += grapheme.text;
      }
      return { node, group, row, offsetTop, spread: spreadOf(preset, random), shift: group[0].shift ?? 0 };
    });
  });

  // Each unit is moved by what its glyphs are off from where the layout put them.
  for (const unit of units.flat()) {
    range.selectNodeContents(unit.node);
    const drawn = range.getBoundingClientRect();
    const wanted = unit.group[0].box;
    unit.node.style.left = `${wanted.left + (wanted.left - (drawn.left - frame.left))}px`;
    unit.node.style.top = `${unit.offsetTop + (wanted.top - (drawn.top - frame.top))}px`;
  }

  // A bar under each marked run on each row it is on.
  const bars = [];
  for (const { line, graphemes } of blocks) {
    const em = line.size;
    const marked = graphemes.filter((grapheme) => grapheme.style === "marker" && !grapheme.space);
    for (const grapheme of marked) {
      const last = bars[bars.length - 1];
      if (last && last.run === grapheme.run && last.line === line && last.row === grapheme.row) last.graphemes.push(grapheme);
      else bars.push({ run: grapheme.run, line, row: grapheme.row, graphemes: [grapheme] });
    }
    for (const bar of bars.filter((each) => each.line === line && !each.node)) {
      const first = bar.graphemes[0];
      const final = bar.graphemes[bar.graphemes.length - 1];
      const bottom = Math.max(...bar.graphemes.map((each) => each.box.bottom));
      const height = MARKER.height * em;
      bar.first = first;
      bar.last = final;
      bar.node = element(markerLayer, {
        position: "absolute",
        left: `${first.box.left - MARKER.side * em}px`,
        top: `${bottom - MARKER.lift * em - height}px`,
        width: `${final.box.right - first.box.left + 2 * MARKER.side * em}px`,
        height: `${height}px`,
        borderRadius: `${MARKER.radius * em}px`,
        background: marker,
      });
    }
  }

  layout.remove();
  range.detach();

  const plan = schedule(
    units.map((line) => line.length),
    { preset, start, gap, pace, duration, exit, markers: bars.length },
  );
  const leaving = PRESETS[preset].mask ? EXIT.masked : EXIT.plain;
  const progress = (span, curve, time) => (span ? ease(curve, (time - span.start) / (span.end - span.start)) : 0);
  const shiftAt = (lineIndex, time) =>
    preset === "blur" ? 1 - ease("expoOut", (time - plan.lines[lineIndex].start) / (TRACKING.length * pace)) : 0;

  // The stage is taken out while it is set and put back after, so each time is painted afresh, whatever was painted
  // before it.
  return (time) => {
    stage.remove();
    units.forEach((line, lineIndex) => {
      const wide = shiftAt(lineIndex, time);
      line.forEach((unit, index) => {
        const enter = progress(plan.lines[lineIndex].units[index], motion.curve, time);
        const leave = progress(plan.exit?.lines[lineIndex][index], leaving.curve, time);
        const { x, y, rotate, scale, opacity, blur } = pose(preset, enter, leave, unit.spread, unit.row.height);
        unit.node.style.transform = `translate(${x + unit.shift * wide}px, ${y}px) rotate(${rotate}deg) scale(${scale})`;
        unit.node.style.opacity = String(opacity);
        unit.node.style.filter = blur > 0 ? `blur(${blur}px)` : "none";
      });
    });
    bars.forEach((bar, index) => {
      const lineIndex = lines.indexOf(bar.line);
      const wide = shiftAt(lineIndex, time);
      const left = bar.first.shift ?? 0;
      const right = bar.last.shift ?? 0;
      const fold = progress(plan.exit?.marker, EXIT.marker.curve, time);
      const open = progress(plan.markers[index], "expoInOut", time);
      const width = parseFloat(bar.node.style.width);
      const stretch = width > 0 ? (width + (right - left) * wide) / width : 1;
      bar.node.style.transformOrigin = fold > 0 ? "100% 50%" : "0% 50%";
      bar.node.style.transform = `translateX(${left * wide}px) scaleX(${(fold > 0 ? 1 - fold : open) * stretch})`;
    });
    root.appendChild(stage);
  };
}
