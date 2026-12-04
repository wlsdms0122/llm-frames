import { lstat, readdir, rm } from "node:fs/promises";
import { join } from "node:path";
import { CACHE, cacheEntry } from "../../render/lib/cache.js";
import { Stop, quoted } from "../../render/lib/stop.js";

const TOOL = "graphics/clean";
const UNUSED = 30;
const DAY = 24 * 60 * 60 * 1000;

const usage = `frames ${TOOL} [--cache <dir>] [--unused <days> | --all] [--dry-run]

Removes from the cache of graphics/render each sequence it has not drawn or found for ${UNUSED} days, or --unused days,
or with --all every sequence, and each partial directory whose drawing process is no longer running. Prints one line
of the directories it removed and kept. Any other file or folder in the cache is left alone.

  --cache <dir>      The cache, an absolute path. Default: ~/Library/Caches/frames-graphics
  --unused <days>    Removes the sequences not used for this many days, a number above 0. Default: ${UNUSED}
  --all              Removes every sequence.
  --dry-run          Removes nothing, and prints what it would remove.
  --help             Prints this help.`;

function parse(argv) {
  const options = { cache: CACHE, unused: null, all: false, dryRun: false };
  for (let index = 0; index < argv.length; index++) {
    const argument = argv[index];
    if (argument === "--help" || argument === "-h") return null;
    if (argument === "--cache" || argument === "--unused") {
      const value = argv[++index];
      if (value === undefined) throw new Stop(`${argument} needs a value`);
      if (argument === "--unused") {
        if (!/^[0-9]+(\.[0-9]+)?$/.test(value) || !(Number(value) > 0)) {
          throw new Stop(`--unused: expected a number above 0, found ${quoted(value)}`);
        }
        options.unused = Number(value);
      } else {
        if (!value.startsWith("/")) throw new Stop(`--cache ${quoted(value)} is not an absolute path, and paths are absolute`);
        options.cache = value;
      }
    } else if (argument === "--all") {
      options.all = true;
    } else if (argument === "--dry-run") {
      options.dryRun = true;
    } else if (argument.startsWith("-")) {
      throw new Stop(`unknown option ${argument}`);
    } else {
      throw new Stop(`no argument is taken, and ${quoted(argument)} is one`);
    }
  }
  if (options.all && options.unused !== null) throw new Stop("--unused and --all are not given together");
  return options;
}

// Whether the process `pid` is running, as far as this user can tell: one of another user's is.
function running(pid) {
  try {
    process.kill(pid, 0);
    return true;
  } catch (error) {
    return error.code === "EPERM";
  }
}

// The bytes of the files under `path`. A file or folder gone while it is read, as a partial directory a running
// graphics/render renames into place, counts nothing.
async function size(path) {
  const info = await lstat(path).catch(() => null);
  if (info === null) return 0;
  if (!info.isDirectory()) return info.size;
  let total = 0;
  for (const name of await readdir(path).catch(() => [])) total += await size(join(path, name));
  return total;
}

function megabytes(bytes) {
  return `${(bytes / 1e6).toFixed(1)} MB`;
}

export async function main(argv) {
  try {
    const options = parse(argv);
    if (options === null) {
      process.stdout.write(`${usage}\n`);
      return 0;
    }
    let names;
    try {
      names = (await readdir(options.cache)).sort();
    } catch (error) {
      if (error.code !== "ENOENT") throw new Stop(`cannot read ${options.cache}: ${error.message}`);
      names = [];
    }
    const before = Date.now() - (options.unused ?? UNUSED) * DAY;
    const removed = { count: 0, bytes: 0 };
    const kept = { count: 0, bytes: 0 };
    for (const name of names) {
      const entry = cacheEntry(name);
      if (entry === null) continue;
      const path = join(options.cache, name);
      const info = await lstat(path).catch(() => null);
      if (!info?.isDirectory()) continue;
      const remove = entry.kind === "partial" ? !running(entry.pid) : options.all || info.mtimeMs < before;
      const counted = remove ? removed : kept;
      counted.count += 1;
      counted.bytes += await size(path);
      if (remove && !options.dryRun) {
        await rm(path, { recursive: true, force: true }).catch((error) => {
          throw new Stop(`cannot remove ${path}: ${error.message}`);
        });
      }
    }
    const directories = `${removed.count} director${removed.count === 1 ? "y" : "ies"}`;
    process.stdout.write(`${TOOL}: ${options.dryRun ? "would remove" : "removed"} ${directories}, ${megabytes(removed.bytes)}; kept ${kept.count}, ${megabytes(kept.bytes)}\n`);
    return 0;
  } catch (error) {
    process.stderr.write(`${TOOL}: ${error instanceof Stop ? error.message : error.stack}\n`);
    return 1;
  }
}
