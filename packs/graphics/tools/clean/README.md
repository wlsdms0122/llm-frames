# graphics/clean

Removes from the cache of [`graphics/render`](../render/README.md) the sequences it has not used for a number of days, or all of them, and the partial directories drawings left behind, and prints one line of what it removed and what it kept.

## Running it

```
frames graphics/clean [--cache <dir>] [--unused <days> | --all] [--dry-run]
```

It is one Node script in the tool's directory of the pack `graphics`, `packs/graphics/tools/clean/`, and needs Node 22.15 or later. It takes no document and prints no document.

| Option | Meaning |
| --- | --- |
| `--cache <dir>` | the cache, an absolute path, the one `graphics/render` is given. Default `~/Library/Caches/frames-graphics` |
| `--unused <days>` | removes the sequences not used for this many days, a number above 0, such as `7` or `0.5`. Default 30 |
| `--all` | removes every sequence. Not given with `--unused` |
| `--dry-run` | removes nothing, and prints what it would remove |
| `--help` | prints the usage |

```
frames graphics/clean --unused 7
```

```
graphics/clean: removed 12 directories, 418.3 MB; kept 5, 96.0 MB
```

The line is on standard output, `would remove` in place of `removed` with `--dry-run`. The counts are of sequence and partial directories, and MB is 1,000,000 bytes of the files in a directory. A cache directory that does not exist removes 0 and is not an error. An option it cannot take stops with `graphics/clean: <reason>` on standard error and exit code 1, as does a cache it cannot read or a directory it cannot remove.

- **Last use.** `graphics/render` sets a sequence directory's modification time to now when it draws the directory and when it finds it for a request, so the time is when the sequence was last drawn or found. A sequence used less than `--unused` days ago is kept.
- **What it removes.** A sequence directory, named by its key of 16 hex digits, not used for `--unused` days, or with `--all` every one; and a partial directory, `<key>.partial-<pid>`, whose process `<pid>` is no longer running, whatever its age. The partial directory of a drawing still running is kept.
- **What it leaves.** Any other file or folder in the cache directory is left as it is and not counted. A filled document names the directories of its sequences, so one whose sequence was removed no longer renders: fill the document with its requests again, which draws what was removed.

## Check

```
node --test --test-concurrency=1 'source/graphics/Tests/clean.test.js'
```

Its test of last use draws with `graphics/render`, so it needs the builds of the [render's check](../render/README.md#check).
