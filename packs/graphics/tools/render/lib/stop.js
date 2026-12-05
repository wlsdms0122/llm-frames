// A reason a tool of this pack stops, printed as `<tool>: <reason>` with exit code 1.
export class Stop extends Error {}

export function quoted(value) {
  return JSON.stringify(value);
}
