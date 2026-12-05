import { createReadStream } from "node:fs";
import { stat } from "node:fs/promises";
import { createServer } from "node:http";
import { extname, join, resolve, sep } from "node:path";

const TYPES = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".json": "application/json",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".webp": "image/webp",
  ".gif": "image/gif",
  ".mp4": "video/mp4",
  ".m4v": "video/mp4",
  ".mov": "video/quicktime",
  ".webm": "video/webm",
  ".gltf": "model/gltf+json",
  ".glb": "model/gltf-binary",
  ".ttf": "font/ttf",
  ".otf": "font/otf",
  ".woff": "font/woff",
  ".woff2": "font/woff2",
};

// Serves a render's pages on 127.0.0.1: the tool's page code under /p/, its libraries under /v/, the directory of
// each scene module and each file the arguments name under /a/<index>/, and the page of each scene under /page/<id>.
// Video is served with byte ranges, which seeking it needs. A request addressed to any other host than its own is
// refused, so a site whose name is made to point at 127.0.0.1 reads nothing.
export async function serve({ page, vendor, mounts }) {
  const documents = new Map();
  const missing = new Set();
  const roots = { p: page, v: vendor };

  function located(path) {
    const [, area, ...rest] = path.split("/");
    if (area === "a") {
      const directory = mounts[Number(rest.shift())];
      return directory ? inside(directory, rest) : null;
    }
    return roots[area] ? inside(roots[area], rest) : null;
  }

  const server = createServer(async (request, response) => {
    const headers = { "Cache-Control": "no-store", "Accept-Ranges": "bytes" };
    if (request.headers.host !== host) {
      response.writeHead(403, headers);
      response.end();
      return;
    }
    const path = decodeURIComponent(new URL(request.url, "http://localhost").pathname);
    if (path.startsWith("/page/") && documents.has(path.slice(6))) {
      response.writeHead(200, { ...headers, "Content-Type": TYPES[".html"] });
      response.end(documents.get(path.slice(6)));
      return;
    }
    const file = located(path);
    const info = file && (await stat(file).catch(() => null));
    if (!info?.isFile()) {
      missing.add(path);
      response.writeHead(404, headers);
      response.end();
      return;
    }
    const type = TYPES[extname(file).toLowerCase()] ?? "application/octet-stream";
    const range = /^bytes=(\d*)-(\d*)$/.exec(request.headers.range ?? "");
    if (range && (range[1] || range[2])) {
      const start = range[1] ? Number(range[1]) : Math.max(0, info.size - Number(range[2]));
      const end = range[1] && range[2] ? Math.min(Number(range[2]), info.size - 1) : info.size - 1;
      if (start > end) {
        response.writeHead(416, { ...headers, "Content-Range": `bytes */${info.size}` });
        response.end();
        return;
      }
      response.writeHead(206, {
        ...headers,
        "Content-Type": type,
        "Content-Length": end - start + 1,
        "Content-Range": `bytes ${start}-${end}/${info.size}`,
      });
      createReadStream(file, { start, end }).pipe(response);
      return;
    }
    response.writeHead(200, { ...headers, "Content-Type": type, "Content-Length": info.size });
    createReadStream(file).pipe(response);
  });
  await new Promise((done) => server.listen(0, "127.0.0.1", done));
  const host = `127.0.0.1:${server.address().port}`;
  const origin = `http://${host}`;
  return {
    origin,
    missing,
    add(id, html) {
      documents.set(id, html);
      return `${origin}/page/${id}`;
    },
    close: () => new Promise((done) => server.close(done)),
  };
}

// `parts` joined under `root`, or null where they lead outside it.
function inside(root, parts) {
  const base = resolve(root);
  const file = resolve(join(base, ...parts));
  return file.startsWith(base + sep) ? file : null;
}
