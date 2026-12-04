// The times a frame's samples are drawn at: `blur` instants spread over the open shutter, centred on the frame's
// time, none before 0.
export function sampleTimes(frame, fps, blur, shutter) {
  const time = frame / fps;
  if (blur <= 1) return [time];
  return Array.from({ length: blur }, (_, index) =>
    Math.max(0, time + (shutter / fps) * ((index + 0.5) / blur - 0.5)),
  );
}

export function frameCount(duration, fps) {
  return Math.max(1, Math.round(duration * fps));
}
