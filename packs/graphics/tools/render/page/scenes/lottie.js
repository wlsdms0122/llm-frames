export const kind = "canvas";
export const quality = { supersample: 2, blur: 5 };
// The arguments that take a file, each with the extensions of a file that reads the files beside it.
export const files = { file: [".json"] };
export const defaults = {
  file: "",
  fit: "contain",
  speed: 1,
  from: null,
  loop: false,
  tint: null,
};

const FITS = { contain: "xMidYMid meet", cover: "xMidYMid slice" };

async function animationOf(file) {
  if (!file.startsWith("/a/")) {
    throw new Error(`file: expected the absolute path of an existing Lottie JSON file, found ${JSON.stringify(file)}`);
  }
  const name = decodeURIComponent(file.slice(file.lastIndexOf("/") + 1));
  const response = await fetch(file);
  if (!response.ok) throw new Error(`file: cannot read ${name}`);
  const data = await response.json().catch(() => {
    throw new Error(`file: expected Lottie JSON, found ${name} that is not JSON`);
  });
  const fields = ["fr", "ip", "op", "w", "h"];
  if (!data || !fields.every((field) => Number.isFinite(data[field])) || !Array.isArray(data.layers) || data.op - data.ip < 1) {
    throw new Error(`file: expected a Lottie animation with ${fields.join(", ")} and layers, found ${name}`);
  }
  // Image assets are read from beside the file.
  const directory = file.slice(0, file.lastIndexOf("/") + 1);
  for (const asset of data.assets ?? []) {
    if (asset.p && !asset.e && !/^(data:|https?:|\/)/.test(asset.u ?? "")) asset.u = directory + (asset.u ?? "");
  }
  return data;
}

// A Lottie animation drawn at its own frame from + t * fr * speed, between whole frames too. With `loop` the frame
// runs round [ip, op) as lottie-web plays a loop; without, it is held at ip before the start and at op - 1 after the end.
export default async function lottie({ canvas, args, lib }) {
  const { file, fit, speed, from, loop, tint } = { ...defaults, ...args };
  if (!(fit in FITS)) throw new Error(`fit: expected one of ${Object.keys(FITS).join(", ")}, found ${JSON.stringify(fit)}`);
  if (from !== null && !Number.isFinite(from)) throw new Error(`from: expected a Lottie frame number, found ${JSON.stringify(from)}`);
  if (tint !== null && (typeof tint !== "string" || !CSS.supports("color", tint))) {
    throw new Error(`tint: expected a colour, found ${JSON.stringify(tint)}`);
  }
  const data = await animationOf(file);
  const { fr, ip, op } = data;
  const start = from ?? ip;
  const player = await lib("lottie");
  const context = canvas.getContext("2d");
  const animation = player.loadAnimation({
    renderer: "canvas",
    loop: false,
    autoplay: false,
    animationData: data,
    rendererSettings: { context, clearCanvas: true, preserveAspectRatio: FITS[fit], dpr: 1 },
  });
  if (!animation.isLoaded) {
    await new Promise((resolve, reject) => {
      animation.addEventListener("DOMLoaded", resolve);
      animation.addEventListener("error", () => reject(new Error(`file: lottie-web cannot load ${file}`)));
    });
  }
  animation.resize(canvas.width, canvas.height);

  function frameAt(time) {
    const frame = start + time * fr * speed;
    if (loop) return ip + ((((frame - ip) % (op - ip)) + (op - ip)) % (op - ip));
    return Math.min(Math.max(frame, ip), op - 1);
  }

  return (time) => {
    animation.goToAndStop(frameAt(time) - ip, true);
    if (tint === null) return;
    context.save();
    context.setTransform(1, 0, 0, 1, 0, 0);
    context.globalCompositeOperation = "source-in";
    context.fillStyle = tint;
    context.fillRect(0, 0, canvas.width, canvas.height);
    context.restore();
  };
}
