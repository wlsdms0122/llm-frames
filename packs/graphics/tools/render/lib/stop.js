// A reason the document cannot be filled, printed as `graphics/render: <reason>`.
export class Stop extends Error {}

export function quoted(value) {
  return JSON.stringify(value);
}
