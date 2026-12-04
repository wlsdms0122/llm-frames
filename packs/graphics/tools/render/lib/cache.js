import { createHash } from "node:crypto";
import { utimes } from "node:fs/promises";
import { homedir } from "node:os";
import { join } from "node:path";

// The cache of drawn requests, which graphics/render fills and graphics/clean empties. It holds a sequence directory
// for each drawn request, named by the request's key, and while a request is drawn, a partial directory named by the
// key and the drawing process's id. A sequence directory's modification time is when it was last drawn or found.
export const CACHE = join(homedir(), "Library", "Caches", "frames-graphics");

const SEQUENCE = /^[0-9a-f]{16}$/;
const PARTIAL = /^([0-9a-f]{16})\.partial-([1-9][0-9]*)$/;

// A request's key: the first 16 hex digits of the SHA-256 of `text`.
export function cacheKey(text) {
  return createHash("sha256").update(text).digest("hex").slice(0, 16);
}

export function sequenceDirectory(cache, key) {
  return join(cache, key);
}

export function partialDirectory(cache, key, pid) {
  return join(cache, `${key}.partial-${pid}`);
}

// What the cache entry named `name` is: `{kind: "sequence", key}`, `{kind: "partial", key, pid}`, or null for a name
// the cache does not give.
export function cacheEntry(name) {
  if (SEQUENCE.test(name)) return { kind: "sequence", key: name };
  const partial = PARTIAL.exec(name);
  return partial ? { kind: "partial", key: partial[1], pid: Number(partial[2]) } : null;
}

// Sets the modification time of the sequence directory `directory` to now, its last use.
export async function used(directory) {
  const now = new Date();
  await utimes(directory, now, now);
}
