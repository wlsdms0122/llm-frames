import assert from "node:assert/strict";
import { execFile, spawn } from "node:child_process";
import { mkdir, mkdtemp, readdir, stat, utimes, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { after, before, describe, test } from "node:test";
import { TOOL, draw, remove, temporary } from "./support.js";

const CLEAN = join(TOOL, "../clean/clean");
const DAY = 24 * 60 * 60 * 1000;

function clean(options) {
  return new Promise((resolve) => {
    execFile(CLEAN, options, (error, stdout, stderr) => resolve({ code: error ? error.code : 0, stdout, stderr }));
  });
}

// The id of a process that has exited.
function deadPid() {
  return new Promise((resolve) => {
    const child = spawn(process.execPath, ["-e", ""]);
    child.on("exit", () => resolve(child.pid));
  });
}

async function directory(path, bytes, daysAgo) {
  await mkdir(path);
  await writeFile(join(path, "00000.png"), Buffer.alloc(bytes));
  const time = new Date(Date.now() - daysAgo * DAY);
  await utimes(path, time, time);
}

// A cache of three sequences used 40, 3 and 0 days ago, of 1, 2 and 3 MB, a partial directory of a process that has
// exited and one of this process, of 0.5 and 0.1 MB, and a file and a folder the cache does not name.
async function fixture(cache) {
  await directory(join(cache, "aaaaaaaaaaaaaaaa"), 1_000_000, 40);
  await directory(join(cache, "bbbbbbbbbbbbbbbb"), 2_000_000, 3);
  await directory(join(cache, "cccccccccccccccc"), 3_000_000, 0);
  await directory(join(cache, `dddddddddddddddd.partial-${await deadPid()}`), 500_000, 0);
  await directory(join(cache, `eeeeeeeeeeeeeeee.partial-${process.pid}`), 100_000, 0);
  await writeFile(join(cache, "notes.txt"), "mine");
  await directory(join(cache, "mine"), 10, 400);
}

describe("clean", () => {
  let root;
  let cache;
  before(async () => {
    root = await temporary();
  });
  after(async () => {
    await remove(root);
  });

  async function made() {
    cache = await mkdtemp(join(root, "cache-"));
    await fixture(cache);
    return cache;
  }

  async function left() {
    return (await readdir(cache)).filter((name) => !name.includes(".partial-")).sort();
  }

  test("removes the sequences not used for 30 days and the partial directories of exited processes", async () => {
    // When
    const sut = await clean(["--cache", await made()]);

    // Then
    assert.equal(sut.code, 0, sut.stderr);
    assert.equal(sut.stdout, "graphics/clean: removed 2 directories, 1.5 MB; kept 3, 5.1 MB\n");
    assert.deepEqual(await left(), ["bbbbbbbbbbbbbbbb", "cccccccccccccccc", "mine", "notes.txt"]);
    assert.deepEqual((await readdir(cache)).filter((name) => name.includes(".partial-")), [`eeeeeeeeeeeeeeee.partial-${process.pid}`]);
  });

  test("removes the sequences not used for --unused days", async () => {
    // When
    const sut = await clean(["--cache", await made(), "--unused", "1"]);

    // Then
    assert.equal(sut.stdout, "graphics/clean: removed 3 directories, 3.5 MB; kept 2, 3.1 MB\n");
    assert.deepEqual(await left(), ["cccccccccccccccc", "mine", "notes.txt"]);
  });

  test("removes every sequence with --all, and leaves what the cache does not name", async () => {
    // When
    const sut = await clean(["--all", "--cache", await made()]);

    // Then
    assert.equal(sut.stdout, "graphics/clean: removed 4 directories, 6.5 MB; kept 1, 0.1 MB\n");
    assert.deepEqual(await left(), ["mine", "notes.txt"]);
  });

  test("removes nothing with --dry-run, and tells what it would remove", async () => {
    // Given
    await made();
    const before = (await readdir(cache)).sort();

    // When
    const sut = await clean(["--cache", cache, "--dry-run"]);

    // Then
    assert.equal(sut.stdout, "graphics/clean: would remove 2 directories, 1.5 MB; kept 3, 5.1 MB\n");
    assert.deepEqual((await readdir(cache)).sort(), before);
  });

  test("removes nothing from a cache that does not exist", async () => {
    // When
    const sut = await clean(["--cache", join(root, "none")]);

    // Then
    assert.equal(sut.code, 0, sut.stderr);
    assert.equal(sut.stdout, "graphics/clean: removed 0 directories, 0.0 MB; kept 0, 0.0 MB\n");
  });

  for (const [options, message] of [
    [["--unused", "0"], '--unused: expected a number above 0, found "0"'],
    [["--unused", "a week"], '--unused: expected a number above 0, found "a week"'],
    [["--unused"], "--unused needs a value"],
    [["--unused", "3", "--all"], "--unused and --all are not given together"],
    [["--cache", "cache"], '--cache "cache" is not an absolute path, and paths are absolute'],
    [["--keep"], "unknown option --keep"],
    [["/path/to/cache"], 'no argument is taken, and "/path/to/cache" is one'],
  ]) {
    test(`stops on ${options.join(" ")}`, async () => {
      // When
      const sut = await clean(["--cache", join(root, "none"), ...options]);

      // Then
      assert.equal(sut.code, 1);
      assert.equal(sut.stdout, "");
      assert.equal(sut.stderr, `graphics/clean: ${message}\n`);
    });
  }

  test("prints its usage with --help", async () => {
    const sut = await clean(["--help"]);
    assert.equal(sut.code, 0);
    assert.match(sut.stdout, /^frames graphics\/clean \[--cache <dir>\] \[--unused <days> \| --all\] \[--dry-run\]/);
  });

  test("render sets a sequence's modification time to now when it draws it and when it finds it", async () => {
    // Given
    const renders = join(root, "renders");
    const request = { scene: "sweep", duration: 0.2 };
    const drawn = await draw(request, renders);
    assert.ok(Date.now() - (await stat(drawn.directory)).mtimeMs < 60_000);
    const old = new Date(Date.now() - 40 * DAY);
    await utimes(drawn.directory, old, old);

    // When
    const sut = await draw(request, renders);

    // Then
    assert.match(sut.stderr, /found in/);
    assert.ok(Date.now() - (await stat(sut.directory)).mtimeMs < 60_000);
  });
});
