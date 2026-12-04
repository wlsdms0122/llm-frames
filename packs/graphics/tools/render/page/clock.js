// The page's clock, set to each sample's time before the scene draws it, so a library that reads the time or waits
// for a frame lands on that sample whatever the real time is. It runs before any other script of the page.
(() => {
  const epoch = Date.UTC(2026, 0, 1);
  const RealDate = Date;
  const callbacks = new Map();
  let now = 0;
  let next = 1;

  performance.now = () => now;
  window.Date = class extends RealDate {
    constructor(...values) {
      if (values.length === 0) super(epoch + now);
      else super(...values);
    }

    static now() {
      return epoch + now;
    }
  };
  window.requestAnimationFrame = (callback) => {
    const id = next++;
    callbacks.set(id, callback);
    return id;
  };
  window.cancelAnimationFrame = (id) => callbacks.delete(id);

  window.__clock = {
    set(milliseconds) {
      now = milliseconds;
      const due = [...callbacks.values()];
      callbacks.clear();
      for (const callback of due) callback(now);
      for (const animation of document.getAnimations()) {
        animation.pause();
        animation.currentTime = now;
      }
    },
  };

  window.__ready = new Promise((resolve, reject) => {
    window.__settle = { resolve, reject };
  });
})();
