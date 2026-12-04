// A 32-bit xorshift generator: each call returns the next number in [0, 1). A seed of 0 starts as 1, since 0 is the
// one state xorshift never leaves.
export function seeded(seed) {
  let state = seed >>> 0 || 1;
  return () => {
    state = (state ^ (state << 13)) >>> 0;
    state = (state ^ (state >>> 17)) >>> 0;
    state = (state ^ (state << 5)) >>> 0;
    return (state % 1e9) / 1e9;
  };
}

export function between(random, low, high) {
  return low + (high - low) * random();
}
