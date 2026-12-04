// The font list a text scene falls back through where its `font` is not given.
export const FONT = `Pretendard, "Apple SD Gothic Neo", "Helvetica Neue", sans-serif`;

// The runs of `text`: `**words**` is accent and `==words==` is marked, and the marks themselves are not drawn.
export function emphasis(text) {
  const runs = [];
  const pattern = /\*\*(.+?)\*\*|==(.+?)==/g;
  let last = 0;
  for (const match of text.matchAll(pattern)) {
    if (match.index > last) runs.push({ text: text.slice(last, match.index), style: "plain" });
    runs.push(match[1] !== undefined ? { text: match[1], style: "accent" } : { text: match[2], style: "marker" });
    last = match.index + match[0].length;
  }
  if (last < text.length) runs.push({ text: text.slice(last), style: "plain" });
  return runs;
}
