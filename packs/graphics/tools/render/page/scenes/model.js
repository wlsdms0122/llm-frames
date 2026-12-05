import { curves } from "../common/ease.js";
import { keyed } from "../common/keys.js";

export const kind = "canvas";
export const quality = { supersample: 2, blur: 5 };
// The arguments that take a file, each with the extensions of a file that reads the files beside it.
export const files = { file: [".gltf"], studio: [] };
export const defaults = {
  file: null,
  move: "turntable",
  keys: null,
  turn: 0,
  tilt: 12,
  fit: 0.72,
  studio: "bright",
  light: 1,
  shadow: true,
  play: null,
};

const MOVES = ["turntable", "hero", "float", "pop", "still"];
const VALUES = ["rx", "ry", "rz", "x", "y", "s"];
const FIELD = 26;
const RADIANS = Math.PI / 180;

// The path of keys each move follows over `duration` seconds. `float` is a function of time, not keys.
function path(move, duration) {
  if (move === "turntable") return [{ at: 0, ry: -20 }, { at: duration, ry: -20 + Math.min(360, 50 * duration), ease: "linear" }];
  if (move === "hero") {
    return [
      { at: 0, ry: -70, y: -0.9, s: 0.85 },
      { at: Math.min(1.6, 0.55 * duration), ry: -12, y: 0, s: 1, ease: "expoOut" },
      { at: duration, ry: 10, s: 1.03, ease: "sineInOut" },
    ];
  }
  if (move === "pop") {
    return [
      { at: 0, s: 0.001, ry: -40 },
      { at: Math.min(0.7, 0.4 * duration), s: 1, ry: 0, ease: "spring" },
      { at: duration, ry: 12, ease: "sineInOut" },
    ];
  }
  return [{ at: 0 }];
}

function floating(time) {
  return {
    ry: 14 * Math.sin((2 * Math.PI * time) / 5),
    rx: 3 * Math.sin((2 * Math.PI * time) / 4),
    y: 0.02 * Math.sin((2 * Math.PI * time) / 3),
  };
}

// The clip `play` names in `clips`, by name or by index.
function clipOf(clips, play) {
  const names = clips.map((clip, index) => (clip.name ? JSON.stringify(clip.name) : `#${index}`));
  const there = clips.length ? `The file's animations: ${names.join(", ")}` : "The file has no animations";
  if (typeof play === "number") {
    if (!Number.isInteger(play) || !clips[play]) throw new Error(`play: no animation has the index ${play}. ${there}`);
    return clips[play];
  }
  const clip = clips.find((candidate) => candidate.name === play);
  if (!clip) throw new Error(`play: no animation is named ${JSON.stringify(play)}. ${there}`);
  return clip;
}

// A soft ellipse of black, 42% at its centre, 16% halfway out and nothing at its edge, on a 1 by 1 plane lying flat.
function contactShadow(THREE) {
  const canvas = document.createElement("canvas");
  canvas.width = 256;
  canvas.height = 256;
  const context = canvas.getContext("2d");
  const gradient = context.createRadialGradient(128, 128, 0, 128, 128, 128);
  gradient.addColorStop(0, "rgba(0, 0, 0, 0.42)");
  gradient.addColorStop(0.5, "rgba(0, 0, 0, 0.16)");
  gradient.addColorStop(1, "rgba(0, 0, 0, 0)");
  context.fillStyle = gradient;
  context.fillRect(0, 0, 256, 256);
  const material = new THREE.MeshBasicMaterial({ map: new THREE.CanvasTexture(canvas), transparent: true, depthWrite: false, toneMapped: false });
  const plane = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), material);
  plane.rotation.x = -Math.PI / 2;
  return plane;
}

// Glass that transmits light shows what is behind it, which is the transparent background, so it would draw black.
// It is drawn as thin clear glass instead.
function prepare(model, anisotropy) {
  model.traverse((object) => {
    if (!object.isMesh) return;
    for (const material of [object.material].flat()) {
      for (const value of Object.values(material)) if (value?.isTexture) value.anisotropy = anisotropy;
      if (material.transmission > 0) {
        material.transmission = 0;
        material.transparent = true;
        material.opacity = Math.min(material.opacity, 0.18);
        material.depthWrite = false;
        material.roughness = Math.min(material.roughness, 0.05);
      }
    }
  });
}

// A glTF model fitted to the frame in a studio, posed by a move or a path of keys, with a soft shadow under it.
export default async function model({ canvas, w, h, duration, args }) {
  const { file, move, keys, turn, tilt, fit, studio, light, shadow, play } = { ...defaults, ...args };
  if (typeof file !== "string" || !/\.(glb|gltf)$/i.test(file)) {
    throw new Error(`file: expected the absolute path of a .glb or .gltf file, found ${JSON.stringify(file)}`);
  }
  if (!/^\/a\/\d+\//.test(file)) throw new Error(`file: expected an absolute path, found ${JSON.stringify(file)}`);
  if (!MOVES.includes(move)) throw new Error(`move: expected one of ${MOVES.join(", ")}, found ${JSON.stringify(move)}`);
  if (!(fit > 0)) throw new Error(`fit: expected a share of the frame above 0, found ${fit}`);
  if (!(Math.abs(tilt) < 90)) throw new Error(`tilt: expected degrees between -90 and 90, found ${tilt}`);
  if (!(light >= 0)) throw new Error(`light: expected a number from 0, found ${light}`);
  if (play !== null && typeof play !== "string" && typeof play !== "number") {
    throw new Error(`play: expected an animation's name or index, found ${JSON.stringify(play)}`);
  }

  const { THREE, renderer: rendererOf, environment, pose, checkedKeys } = await import("../common/studio.js");
  const { GLTFLoader } = await import("three/addons/loaders/GLTFLoader.js");
  const route = keys === null ? (move === "float" ? null : path(move, duration)) : checkedKeys(keys, VALUES, curves);

  const gltf = await new GLTFLoader().loadAsync(file).catch((error) => {
    throw new Error(`file: cannot read the model ${decodeURIComponent(file.split("/").pop())}: ${error.message}`);
  });
  const mixer = play === null ? null : new THREE.AnimationMixer(gltf.scene);
  mixer?.clipAction(clipOf(gltf.animations, play)).play();

  const renderer = rendererOf(canvas);
  const scene = new THREE.Scene();
  scene.environment = await environment(renderer, studio);
  scene.environmentIntensity = light;
  const sun = new THREE.DirectionalLight(0xffffff, 1.2 * light);
  sun.position.set(-2, 4, 3);
  scene.add(sun);

  const body = gltf.scene;
  prepare(body, renderer.capabilities.getMaxAnisotropy());
  const bounds = new THREE.Box3().setFromObject(body);
  if (bounds.isEmpty()) throw new Error("file: the model has nothing to draw");
  const extent = bounds.getSize(new THREE.Vector3());
  const k = 1 / Math.max(extent.y, 0.8 * extent.x, 0.8 * extent.z);
  const height = extent.y * k;
  const radius = 0.5 * extent.length() * k;
  body.position.sub(bounds.getCenter(new THREE.Vector3()));

  const fitted = new THREE.Group();
  fitted.scale.setScalar(k);
  fitted.rotation.y = turn * RADIANS;
  fitted.add(body);
  const turner = new THREE.Group();
  turner.add(fitted);
  const mover = new THREE.Group();
  mover.add(turner);
  scene.add(mover);
  if (shadow) {
    const floor = contactShadow(THREE);
    floor.scale.set(2.2 * radius, 1.4 * radius, 1);
    floor.position.y = -height / 2;
    mover.add(floor);
  }

  const reach = FIELD / 2;
  const tangent = Math.tan(reach * RADIANS);
  const distance = Math.max(radius / (fit * tangent), radius / (fit * tangent * (w / h)));
  const camera = new THREE.PerspectiveCamera(FIELD, w / h, distance / 100, distance + 10 * radius);
  camera.position.set(0, distance * Math.sin(tilt * RADIANS), distance * Math.cos(tilt * RADIANS));
  camera.lookAt(0, 0, 0);

  return (time) => {
    pose(turner, mover, route ? keyed(route, time) : floating(time), height);
    mixer?.setTime(time);
    renderer.render(scene, camera);
  };
}
