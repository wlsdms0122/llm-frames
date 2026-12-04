export function clamp(value, low = 0, high = 1) {
  return Math.min(high, Math.max(low, value));
}

export function quartOut(k) {
  return 1 - (1 - k) ** 4;
}

export function backOutWith(overshoot) {
  return (k) => 1 + (overshoot + 1) * (k - 1) ** 3 + overshoot * (k - 1) ** 2;
}

export function bounceOut(k) {
  const n = 7.5625;
  const d = 2.75;
  if (k < 1 / d) return n * k * k;
  if (k < 2 / d) return n * (k - 1.5 / d) ** 2 + 0.75;
  if (k < 2.5 / d) return n * (k - 2.25 / d) ** 2 + 0.9375;
  return n * (k - 2.625 / d) ** 2 + 0.984375;
}

// 2^(10k − 10) moved and scaled to run from 0 at 0 to 1 at 1, so a curve made of it starts and ends without a jump.
function expoIn(k) {
  return (2 ** (10 * k - 10) - 2 ** -10) / (1 - 2 ** -10);
}

// The curves an `ease` argument and a key's `ease` name.
export const curves = {
  linear: (k) => k,
  in: (k) => k ** 3,
  out: (k) => 1 - (1 - k) ** 3,
  inOut: (k) => (k < 0.5 ? 4 * k ** 3 : 1 - (-2 * k + 2) ** 3 / 2),
  expoOut: (k) => 1 - expoIn(1 - k),
  expoIn,
  expoInOut: (k) => (k < 0.5 ? expoIn(2 * k) / 2 : 1 - expoIn(2 - 2 * k) / 2),
  quintOut: (k) => 1 - (1 - k) ** 5,
  sineInOut: (k) => -(Math.cos(Math.PI * k) - 1) / 2,
  backOut: backOutWith(1.70158),
  spring: (k) => 1 - Math.exp(-6.5 * k) * Math.cos(9 * k),
};

// `curve` at `k` clamped to [0, 1]. `curve` is a name of `curves` or a function.
export function ease(curve, k) {
  const shape = typeof curve === "function" ? curve : curves[curve];
  return shape(clamp(k));
}
