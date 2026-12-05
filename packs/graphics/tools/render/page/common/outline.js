// Outlines of line icons and the morph from one to another. An outline is a list of subpaths, each an SVG path string
// in absolute commands. A morph works on the subpaths sampled into points: each subpath of one outline is paired
// with one of the other, and the points of a pair turn about their centres from one to the other.

const ARGUMENTS = { M: 2, L: 2, H: 1, V: 1, C: 6, S: 4, Q: 4, T: 2, A: 7, Z: 0 };

// The commands of path data `d`: [{command, values}], with the arguments of a repeated command each a command of
// their own, and the arguments after a move lines.
export function commands(d) {
  const list = [];
  let at = 0;
  const skip = () => {
    while (at < d.length && /[\s,]/.test(d[at])) at++;
  };
  const number = () => {
    skip();
    const match = /^[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/.exec(d.slice(at));
    if (!match) throw new Error(`path data: expected a number at ${at} of ${JSON.stringify(d)}`);
    at += match[0].length;
    return Number(match[0]);
  };
  const flag = () => {
    skip();
    if (d[at] !== "0" && d[at] !== "1") throw new Error(`path data: expected an arc flag at ${at} of ${JSON.stringify(d)}`);
    return Number(d[at++]);
  };
  let command = null;
  for (skip(); at < d.length; skip()) {
    if (/[a-zA-Z]/.test(d[at])) {
      command = d[at++];
      if (!(command.toUpperCase() in ARGUMENTS)) throw new Error(`path data: unknown command ${JSON.stringify(command)}`);
    } else if (command === null || command === "z" || command === "Z") {
      throw new Error(`path data: expected a command at ${at} of ${JSON.stringify(d)}`);
    }
    const upper = command.toUpperCase();
    const values = upper === "A"
      ? [number(), number(), number(), flag(), flag(), number(), number()]
      : Array.from({ length: ARGUMENTS[upper] }, number);
    list.push({ command, values });
    if (upper === "M") command = command === "M" ? "L" : "l";
  }
  return list;
}

const format = (value) => String(Math.round(value * 1e6) / 1e6);

// The subpaths of path data `d`, each [{command, values}] in absolute M, L, C, S, Q, T, A and Z.
export function absolute(d) {
  const subpaths = [];
  let current = null;
  let x = 0;
  let y = 0;
  let startX = 0;
  let startY = 0;
  for (const { command, values } of commands(d)) {
    const upper = command.toUpperCase();
    const relative = command !== upper;
    const dx = relative ? x : 0;
    const dy = relative ? y : 0;
    if (upper === "M") {
      x = values[0] + dx;
      y = values[1] + dy;
      startX = x;
      startY = y;
      current = [{ command: "M", values: [x, y] }];
      subpaths.push(current);
      continue;
    }
    if (!current) {
      current = [{ command: "M", values: [x, y] }];
      subpaths.push(current);
    }
    if (upper === "Z") {
      current.push({ command: "Z", values: [] });
      x = startX;
      y = startY;
      current = null;
      continue;
    }
    let written;
    if (upper === "H") written = { command: "L", values: [values[0] + dx, y] };
    else if (upper === "V") written = { command: "L", values: [x, values[0] + dy] };
    else if (upper === "A") written = { command: "A", values: [...values.slice(0, 5), values[5] + dx, values[6] + dy] };
    else written = { command: upper, values: values.map((value, index) => value + (index % 2 ? dy : dx)) };
    current.push(written);
    x = written.values.at(-2);
    y = written.values.at(-1);
  }
  return subpaths;
}

export function pathString(subpath) {
  return subpath.map(({ command, values }) => command + values.map(format).join(" ")).join(" ");
}

const number = (element, name, fallback = 0) => {
  const value = element.getAttribute(name);
  return value === null || value === "" ? fallback : Number(value);
};

// The path data of an SVG shape element: path, circle, ellipse, rect, line, polyline or polygon.
export function shapePath(element) {
  const tag = element.tagName.toLowerCase();
  if (tag === "path") return element.getAttribute("d") ?? "";
  if (tag === "circle" || tag === "ellipse") {
    const cx = number(element, "cx");
    const cy = number(element, "cy");
    const rx = tag === "circle" ? number(element, "r") : number(element, "rx");
    const ry = tag === "circle" ? rx : number(element, "ry");
    return `M${cx - rx} ${cy}A${rx} ${ry} 0 1 0 ${cx + rx} ${cy}A${rx} ${ry} 0 1 0 ${cx - rx} ${cy}Z`;
  }
  if (tag === "rect") {
    const x = number(element, "x");
    const y = number(element, "y");
    const w = number(element, "width");
    const h = number(element, "height");
    const given = [element.getAttribute("rx"), element.getAttribute("ry")].map((value) => (value === null ? null : Number(value)));
    const rx = Math.min(w / 2, given[0] ?? given[1] ?? 0);
    const ry = Math.min(h / 2, given[1] ?? given[0] ?? 0);
    if (rx === 0 || ry === 0) return `M${x} ${y}H${x + w}V${y + h}H${x}Z`;
    const arc = (toX, toY) => `A${rx} ${ry} 0 0 1 ${toX} ${toY}`;
    return `M${x + rx} ${y}H${x + w - rx}${arc(x + w, y + ry)}V${y + h - ry}${arc(x + w - rx, y + h)}H${x + rx}${arc(x, y + h - ry)}V${y + ry}${arc(x + rx, y)}Z`;
  }
  if (tag === "line") {
    return `M${number(element, "x1")} ${number(element, "y1")}L${number(element, "x2")} ${number(element, "y2")}`;
  }
  if (tag === "polyline" || tag === "polygon") {
    const values = (element.getAttribute("points") ?? "").trim().split(/[\s,]+/).map(Number);
    let d = "";
    for (let index = 0; index + 1 < values.length; index += 2) d += `${index ? "L" : "M"}${values[index]} ${values[index + 1]}`;
    return tag === "polygon" ? `${d}Z` : d;
  }
  return "";
}

// A sampled subpath: `points` [[x, y], ...], whose last point is its first where it is `closed`.
function centre(points, closed) {
  const unique = closed ? points.slice(0, -1) : points;
  let x = 0;
  let y = 0;
  for (const point of unique) {
    x += point[0];
    y += point[1];
  }
  return [x / unique.length, y / unique.length];
}

function radius(points, at) {
  let sum = 0;
  for (const point of points) sum += Math.hypot(point[0] - at[0], point[1] - at[1]);
  return sum / points.length;
}

// The ways `points` can be read: both directions, and from every point where it is closed.
function readings(points, closed) {
  if (!closed) return [points, [...points].reverse()];
  const ring = points.slice(0, -1);
  const list = [];
  for (const order of [ring, [...ring].reverse()]) {
    for (let start = 0; start < order.length; start++) {
      const turned = order.slice(start).concat(order.slice(0, start));
      list.push(turned.concat([turned[0]]));
    }
  }
  return list;
}

// The squared distance between two readings, each point taken from its own centre.
function distance(a, aCentre, b, bCentre) {
  let sum = 0;
  for (let index = 0; index < a.length; index++) {
    sum += (a[index][0] - aCentre[0] - b[index][0] + bCentre[0]) ** 2 + (a[index][1] - aCentre[1] - b[index][1] + bCentre[1]) ** 2;
  }
  return sum;
}

const wrap = (angle) => angle - 2 * Math.PI * Math.round(angle / (2 * Math.PI));

// The move of one subpath into another, of the same number of points: one is read in the way that moves its points
// least about the centres, and each point turns about the moving centre by one rotation shared by the subpath and
// its own remainder, from the source's radius to the target's.
function move(source, target) {
  const sourceCentre = centre(source.points, source.closed);
  const targetCentre = centre(target.points, target.closed);
  const turnSource = source.closed && !target.closed;
  const fixed = turnSource ? target.points : source.points;
  const fixedCentre = turnSource ? targetCentre : sourceCentre;
  const turnedCentre = turnSource ? sourceCentre : targetCentre;
  let best = null;
  let bestCost = Infinity;
  for (const reading of readings(turnSource ? source.points : target.points, turnSource ? source.closed : target.closed)) {
    const cost = distance(fixed, fixedCentre, reading, turnedCentre);
    if (cost < bestCost) {
      bestCost = cost;
      best = reading;
    }
  }
  const from = turnSource ? best : source.points;
  const to = turnSource ? target.points : best;
  const polar = (points, at) => points.map(([x, y]) => [Math.hypot(x - at[0], y - at[1]), Math.atan2(y - at[1], x - at[0])]);
  const a = polar(from, sourceCentre);
  const b = polar(to, targetCentre);
  let sine = 0;
  let cosine = 0;
  for (let index = 0; index < a.length; index++) {
    const weight = a[index][0] * b[index][0];
    const turn = b[index][1] - a[index][1];
    sine += weight * Math.sin(turn);
    cosine += weight * Math.cos(turn);
  }
  const shared = sine === 0 && cosine === 0 ? 0 : Math.atan2(sine, cosine);
  const turns = a.map((point, index) => shared + wrap(b[index][1] - point[1] - shared));
  return { from: a, to: b, turns, sourceCentre, targetCentre, closed: source.closed && target.closed };
}

// The pairs of subpaths a morph moves: the subpaths of `source` and `target` paired nearest first by centre and
// size, and each left over moved into, or grown out of, the nearest subpath of the other side.
export function pairs(source, target) {
  const describe = (subpath) => {
    const at = centre(subpath.points, subpath.closed);
    return { subpath, at, size: radius(subpath.points, at) };
  };
  const a = source.map(describe);
  const b = target.map(describe);
  const cost = (p, q) => Math.hypot(p.at[0] - q.at[0], p.at[1] - q.at[1]) + Math.abs(p.size - q.size);
  const candidates = [];
  a.forEach((p, i) => b.forEach((q, j) => candidates.push({ i, j, cost: cost(p, q) })));
  candidates.sort((x, y) => x.cost - y.cost || x.i - y.i || x.j - y.j);
  const takenA = new Set();
  const takenB = new Set();
  const list = [];
  for (const { i, j } of candidates) {
    if (takenA.has(i) || takenB.has(j)) continue;
    takenA.add(i);
    takenB.add(j);
    list.push(move(a[i].subpath, b[j].subpath));
  }
  const nearest = (p, side) => side.reduce((best, q) => (cost(p, q) < cost(p, best) ? q : best));
  a.forEach((p, i) => {
    if (!takenA.has(i)) list.push(move(p.subpath, nearest(p, b).subpath));
  });
  b.forEach((q, j) => {
    if (!takenB.has(j)) list.push(move(nearest(q, a).subpath, q.subpath));
  });
  return list;
}

// The points of a pair at progress `k` from 0 to 1.
export function between(pair, k) {
  const cx = pair.sourceCentre[0] + (pair.targetCentre[0] - pair.sourceCentre[0]) * k;
  const cy = pair.sourceCentre[1] + (pair.targetCentre[1] - pair.sourceCentre[1]) * k;
  return pair.from.map(([r, angle], index) => {
    const length = r + (pair.to[index][0] - r) * k;
    const turned = angle + pair.turns[index] * k;
    return [cx + length * Math.cos(turned), cy + length * Math.sin(turned)];
  });
}
