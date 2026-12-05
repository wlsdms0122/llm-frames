import { ease } from "./ease.js";

// The values a path of keys gives at `time`. Each value is interpolated over the keys that hold it alone, holds its
// first value before them and its last after them, and a key's `ease` shapes the span that ends on it.
export function keyed(keys, time) {
  const ordered = keys.map((key, index) => ({ key, index })).sort((a, b) => a.key.at - b.key.at || a.index - b.index);
  const names = new Set(ordered.flatMap(({ key }) => Object.keys(key)));
  names.delete("at");
  names.delete("ease");
  const values = {};
  for (const name of names) {
    const holding = ordered.map(({ key }) => key).filter((key) => name in key);
    const first = holding[0];
    const last = holding[holding.length - 1];
    if (time <= first.at) {
      values[name] = first[name];
    } else if (time >= last.at) {
      values[name] = last[name];
    } else {
      const next = holding.findIndex((key) => key.at > time);
      const from = holding[next - 1];
      const to = holding[next];
      const progress = ease(to.ease ?? "inOut", (time - from.at) / (to.at - from.at));
      values[name] = from[name] + (to[name] - from[name]) * progress;
    }
  }
  return values;
}
