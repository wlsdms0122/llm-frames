// What the 3D scenes share: the renderer, the studio that lights them, and the pose a path of keys gives. A scene
// imports this module inside its default function, since three is a bare import only the page resolves.
import * as THREE from "three";
import { HDRLoader } from "three/addons/loaders/HDRLoader.js";

export { THREE };

// A renderer drawing into the whole of `canvas`, transparent where nothing is drawn, in sRGB with neutral tone
// mapping.
export function renderer(canvas) {
  const sut = new THREE.WebGLRenderer({ canvas, alpha: true, antialias: true, preserveDrawingBuffer: true, premultipliedAlpha: true });
  sut.setPixelRatio(1);
  sut.setSize(canvas.width, canvas.height, false);
  sut.setClearColor(0x000000, 0);
  sut.outputColorSpace = THREE.SRGBColorSpace;
  sut.toneMapping = THREE.NeutralToneMapping;
  return sut;
}

const WALLS = { dark: "#0b0c0f", bright: "#d8dadf" };

// The glowing panels of the room, each facing into it: size, centre, brightness as a multiple of white, rotation.
const PANELS = [
  { size: [5, 2.2], at: [0, 3.9, 0.5], brightness: 5, rotation: [Math.PI / 2, 0, 0] },
  { size: [0.9, 5], at: [-5.8, 0.4, 1.5], brightness: 3.6, rotation: [0, Math.PI / 2, 0] },
  { size: [0.7, 5], at: [5.8, 0.6, -0.5], brightness: 2.6, rotation: [0, -Math.PI / 2, 0] },
  { size: [3.2, 1.4], at: [1.5, 0.8, 5.9], brightness: 1.2, rotation: [0, Math.PI, 0] },
  { size: [2.5, 1.2], at: [-1.5, 1.2, -5.9], brightness: 1.6, rotation: [0, 0, 0] },
];

function room(walls) {
  const scene = new THREE.Scene();
  scene.add(new THREE.Mesh(new THREE.BoxGeometry(12, 8, 12), new THREE.MeshBasicMaterial({ color: walls, side: THREE.BackSide })));
  for (const panel of PANELS) {
    const color = new THREE.Color(panel.brightness, panel.brightness, panel.brightness);
    const mesh = new THREE.Mesh(new THREE.PlaneGeometry(...panel.size), new THREE.MeshBasicMaterial({ color, side: THREE.DoubleSide }));
    mesh.position.set(...panel.at);
    mesh.rotation.set(...panel.rotation);
    scene.add(mesh);
  }
  return scene;
}

function dispose(scene) {
  scene.traverse((object) => {
    object.geometry?.dispose();
    object.material?.dispose();
  });
}

// The environment map `studio` gives: `dark` or `bright`, the same room of soft boxes with dark or pale walls, or
// the URL of an equirectangular `.hdr` image.
export async function environment(renderer, studio) {
  const generator = new THREE.PMREMGenerator(renderer);
  try {
    if (typeof studio === "string" && Object.hasOwn(WALLS, studio)) {
      const scene = room(WALLS[studio]);
      const texture = generator.fromScene(scene, 0.02).texture;
      dispose(scene);
      return texture;
    }
    if (typeof studio === "string" && /^\/a\/\d+\/.*\.hdr$/i.test(studio)) {
      const image = await new HDRLoader().loadAsync(studio).catch(() => {
        throw new Error(`studio: cannot read the HDR image ${studio}`);
      });
      image.mapping = THREE.EquirectangularReflectionMapping;
      const texture = generator.fromEquirectangular(image).texture;
      image.dispose();
      return texture;
    }
    throw new Error(`studio: expected dark, bright or the absolute path of an .hdr file, found ${JSON.stringify(studio)}`);
  } finally {
    generator.dispose();
  }
}

const RADIANS = Math.PI / 180;

// Puts a pose on two groups: `turner` takes the rotation `rx`, `ry`, `rz` in degrees, applied y, then x, then z;
// `mover` takes the position `x`, `y` in units of `unit` and the scale `s`. A value the pose lacks is its rest value.
export function pose(turner, mover, values, unit) {
  turner.rotation.order = "YXZ";
  turner.rotation.set((values.rx ?? 0) * RADIANS, (values.ry ?? 0) * RADIANS, (values.rz ?? 0) * RADIANS);
  mover.position.set((values.x ?? 0) * unit, (values.y ?? 0) * unit, 0);
  mover.scale.setScalar(values.s ?? 1);
}

// `keys` checked as a path of keys: a list of objects, each with a number `at`, numbers for the values it holds, and
// an optional `ease` among `curves`.
export function checkedKeys(keys, names, curves) {
  if (!Array.isArray(keys) || keys.length === 0) throw new Error(`keys: expected a list of at least one key, found ${JSON.stringify(keys)}`);
  keys.forEach((key, index) => {
    const where = `keys[${index}]`;
    if (!key || typeof key !== "object" || Array.isArray(key)) throw new Error(`${where}: expected an object, found ${JSON.stringify(key)}`);
    if (typeof key.at !== "number" || !Number.isFinite(key.at)) throw new Error(`${where}.at: expected seconds, found ${JSON.stringify(key.at)}`);
    for (const [name, value] of Object.entries(key)) {
      if (name === "at") continue;
      if (name === "ease") {
        if (typeof value !== "string" || !Object.hasOwn(curves, value)) throw new Error(`${where}.ease: no curve is named ${JSON.stringify(value)}`);
      } else if (!names.includes(name)) {
        throw new Error(`${where}: unknown key ${JSON.stringify(name)}. Allowed: at, ease, ${names.join(", ")}`);
      } else if (typeof value !== "number" || !Number.isFinite(value)) {
        throw new Error(`${where}.${name}: expected a number, found ${JSON.stringify(value)}`);
      }
    }
  });
  return keys;
}
