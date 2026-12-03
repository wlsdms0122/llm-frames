# FRAMES-31: Frame blending

Status: draft

## Summary

How a clip whose media is a video or an image sequence shows the media time between two of its frames, as After Effects', Premiere Pro's and Final Cut Pro's Frame Blending and DaVinci Resolve's Frame Blend do: a clip's `frameBlending`, a boolean, `false` by default; the picture at media time m as the frame whose interval holds m mixed with the next frame by how far m lies between their timestamps; the form it is computed in; what stays on the first of the two frames; and what the rule gives under slow motion, media at another frame rate, reverse, holds, handles and loops, and what it costs.

## Motivation

A clip at speed 0.25 of 25 fps media in a 25 fps sequence shows each media frame on four output frames in a row, and the picture steps four times a second. A clip of 24 fps media in a 30 fps sequence shows one media frame of every four on two output frames, and the motion judders. Editors offer frame blending for both: the picture between two frames is a mix of the two, weighted by where the media time lies between them. Without it in frames, a tool could come near only by baking mixed media: it would compute, for every output frame, the media time the clip's time map gives, with its `in`, `speed`, `loop`, `timeRemap` and its eases, its handles under transitions and its clamps at the media's ends, which is evaluation itself ([FRAMES-8](../FRAMES-8/SPEC.md)), and write a new file each time the edit changes. Two such tools would pick different frames and weights, and a compound clip that stacks two copies of a clip at partial opacity does not mix them, since source-over at partial alpha weighs the lower copy by 1 - αs ([FRAMES-29](../FRAMES-29/SPEC.md#motivation)). The weights come from the pinned timestamps and the time map alone, no fact a tool could write as one value, so mixing the two frames is frames's ([FRAMES-25](../FRAMES-25/SPEC.md)).

## Rules

**A clip with `frameBlending` shows at media time m the two frames of its media around m, each weighted by how near m lies to it.** Every case follows from that sentence at the m the clip's time map gives, so no speed, direction or rate adds a rule.

### The key

A clip's `frameBlending` is `true` or `false`, and `false` by default. It is taken by a clip whose media is a video or an image sequence, in the rows of [FRAMES-7](../FRAMES-7/SPEC.md#rules) that say so.

- It is a boolean, so it is static ([FRAMES-4](../FRAMES-4/SPEC.md)), and a keyframe that writes it stops.
- A theme's `defaults` and a style do not set it, since it is none of the keys a clip takes over its look ([FRAMES-22](../FRAMES-22/SPEC.md#rules)).
- A sequence's `format` does not take it. Each clip writes its own.

### The picture

For a clip with `frameBlending` at media time m, after the clamp of [FRAMES-8](../FRAMES-8/SPEC.md#the-time-map-at-every-instant) to the media's first and last frame:

- Frame i is the frame whose presentation interval holds m ([FRAMES-3](../FRAMES-3/SPEC.md#rules)). tᵢ is its timestamp and tᵢ₊₁ the next frame's, as the resolved document pins them ([FRAMES-19](../FRAMES-19/SPEC.md)), for an image sequence frame index / fps.
- m, tᵢ and tᵢ₊₁ are each rounded to the nearest whole microsecond, as a frame is picked ([FRAMES-3](../FRAMES-3/SPEC.md#rules)), and the weight is w = (m - tᵢ) / (tᵢ₊₁ - tᵢ) of those whole microseconds, computed in floating point of 64 bits. Since frame i holds m, w is at least 0 and below 1.
- Where frame i is the media's last frame, w is 0. Where w is 0 the picture is frame i, as without the key.
- Where w is above 0, the picture is the **mixed picture** of frame i and frame i + 1: at each pixel of the media pixel grid ([FRAMES-3](../FRAMES-3/SPEC.md#rules)), with Fᵢ and Fᵢ₊₁ a premultiplied colour component or the alpha of the two frames,

```
F = Fᵢ + w × (Fᵢ₊₁ - Fᵢ)
```

- Each component is computed in floating point of 32 bits or more. The formula is form-free: it reads the frames in the form the `compositing` of the sequence that holds the clip names, a compound clip's own inside it, and mixes code values under `encoded` and light under `linear` ([FRAMES-26](../FRAMES-26/SPEC.md#compositing)).
- The mixed picture is what the clip shows where it would show frame i: its crop, filter, mask, border, shadow, transform and resampling apply to it as to a frame ([FRAMES-20](../FRAMES-20/SPEC.md#pictures)).
- Only frame i and frame i + 1 are read, at every speed. The frames a clip passes between two output frames are not read.
- Frame i is the frame the clip shows for every other rule ([FRAMES-3](../FRAMES-3/SPEC.md#rules)): its clip motion and a corner pin's homography ([FRAMES-12](../FRAMES-12/SPEC.md), [FRAMES-27](../FRAMES-27/SPEC.md#a-corner-pin-with-motion)), the media time the commands report ([FRAMES-23](../FRAMES-23/SPEC.md)) and the frame `extract` reads.
- Frame blending acts on pictures only. A clip's sound, the mix plan and the mixer are as without it ([FRAMES-20](../FRAMES-20/SPEC.md#the-mix-plan)).
- A transition's cover and matte take no clip keys ([FRAMES-14](../FRAMES-14/SPEC.md)), so they show the frame whose interval holds the media time their progress gives.

The form Fᵢ + w × (Fᵢ₊₁ - Fᵢ) is chosen over (1 - w) × Fᵢ + w × Fᵢ₊₁ because it gives Fᵢ back exactly where the two frames are equal. Under `encoded` the formula reads the frames as they are given, so a clip whose frames are all equal shows, with the key, the same picture bit for bit as without it. Under `linear` the frames are read in the linear form, so the mixed picture of two equal frames is that frame in the linear form, and it is the frame without the key bit for bit only as far as a renderer's conversion into that form and back gives it.

### What the rule gives

The media time m is whatever the time map gives at the frame's instant ([FRAMES-8](../FRAMES-8/SPEC.md#the-time-map-at-every-instant)). Each example below is the rule at that m, and none adds to it. The examples are of 1920 by 1080 media.

- **Slow motion.** At speed 0.25 of 25 fps media in a 25 fps sequence, m advances a quarter of a frame each output frame, so w runs 0, 0.25, 0.5, 0.75, 0 and each media frame dissolves into the next over four output frames.
- **Media at another frame rate, at speed 1.** 24 fps media in a 30 fps sequence gives m = 0.8 k frames at output frame k, so w cycles 0, 0.8, 0.6, 0.4, 0.2. 60 fps media in a 24 fps sequence gives m = 2.5 k frames, so w alternates 0 and 0.5.
- **Speed above 1.** At speed 2.5 of 25 fps media in a 25 fps sequence, w alternates 0 and 0.5, and of the two or three frames passed between output frames only the two around m are read.
- **Reverse.** Under a negative `speed` or a falling `timeRemap` the picture is the same two frames at the same weight as at that m played forward: the rule reads where m lies, not where it moves.
- **Holds.** A `timeRemap` that holds one value holds one picture: the frame when the value is a timestamp, and a mixed picture when it lies between two. `probe --frames` prints the timestamps a hold is written on ([FRAMES-23](../FRAMES-23/SPEC.md)).
- **The ends of the media.** Before the first frame m is clamped to its timestamp, so w is 0. At the last frame w is 0. No time past the media is read.
- **The ends of the clip.** The next frame is the media's, not the clip's. A clip whose `in` lies between two timestamps mixes the frame before `in` with the one after it from its first output frame. In a transition's handles m runs on and the picture mixes as inside the clip. A connected clip past `out` without `loop` holds at the timestamp of its last frame before `out` ([FRAMES-8](../FRAMES-8/SPEC.md#the-time-map-at-every-instant)), so w is 0 there. A looping clip's output frames just before the wrap mix in the frame after `out`.
- **Variable frame rate.** tᵢ and tᵢ₊₁ are the frames' own timestamps, so the weight follows each real interval.
- **Alpha.** An opaque frame mixed with a transparent one at w 0.5 is half covered, as the mean of motion blur is ([FRAMES-29](../FRAMES-29/SPEC.md#the-mean)).
- **Nested sequences.** A compound clip or a template instance takes no `frameBlending` ([FRAMES-7](../FRAMES-7/SPEC.md#rules)). The clips inside it mix by their own keys at the nested time its clock carries ([FRAMES-3](../FRAMES-3/SPEC.md#rules)), so a slowed compound clip whose video has the key is mixed inside.
- **Motion blur.** The mixed picture is content, and it is the same in every sample of a frame ([FRAMES-29](../FRAMES-29/SPEC.md#what-a-sample-moves-and-what-it-holds)), so the two features apply together and neither reads the other.

## Interactions

The key is in the tables of [FRAMES-7](../FRAMES-7/SPEC.md), with where it is taken and where it stops. Which frame a media time shows and the microsecond rounding are [FRAMES-3](../FRAMES-3/SPEC.md), and the time map, its clamps and the hold past `out` are [FRAMES-8](../FRAMES-8/SPEC.md). Clip motion stays on frame i ([FRAMES-12](../FRAMES-12/SPEC.md)), and so does a corner pin's homography ([FRAMES-27](../FRAMES-27/SPEC.md)). The resolved document writes every such clip's `frameBlending` ([FRAMES-19](../FRAMES-19/SPEC.md)). A media source in the display list carries the weight as `frameBlend` ([FRAMES-20](../FRAMES-20/SPEC.md)). The renderer reads both frames and mixes them, and the decoder is asked for both ([FRAMES-21](../FRAMES-21/SPEC.md)). The `evaluate`, `locate` and `timeline` commands report the second frame and its weight ([FRAMES-23](../FRAMES-23/SPEC.md)), and the check is in [FRAMES-24](../FRAMES-24/SPEC.md). The mix is a form-free formula of [FRAMES-26](../FRAMES-26/SPEC.md#compositing). A mixed picture is content under motion blur ([FRAMES-29](../FRAMES-29/SPEC.md)). The memory limit counts both frames and not the mixed picture ([FRAMES-30](../FRAMES-30/SPEC.md)).

## Alternatives considered

An enum on the clip, with values for sampling, mixing and optical flow, as Premiere Pro's Time Interpolation and DaVinci Resolve's Retime Process are: optical flow is a tool's (below), so the engine would hold two values, and an enum of two values with no third to come is a boolean. `motionBlur` sets the pattern for a switch on a clip ([FRAMES-29](../FRAMES-29/SPEC.md)).

Two keys, one for a speed change and one for media at another frame rate, as Final Cut Pro keeps its Video Quality and Rate Conform apart: frames does not tell one from the other, since both are a media time between two timestamps, so the two keys would be two names for one rule, and a clip at speed 0.5 of 24 fps media in a 30 fps sequence would need both.

The picture drawn as two `picture` items, frame i + 1 at opacity w over frame i: source-over at partial alpha is not a mix, so a frame with transparency would come out wrong, and the clip's filter, border, shadow, mask and track matte would each apply twice, a filter that is not linear seeing two pictures where the clip has one. The mix belongs to the source, before everything the picture does.

Mixing in the decoder: the decoder gives frames by index and is shared by plays through the renderer's cache ([FRAMES-21](../FRAMES-21/SPEC.md)). A mixed picture would be a request of its own, keyed by a weight, that the cache could not share with a play of the same frames without the key, and the decoder does not know the list's `compositing`. The renderer mixes two pictures it already holds.

Snapping and scene detection, as ffmpeg's `framerate` filter copies a frame where the weight is below 15/256 or above 240/256 and where a scene change score passes a threshold: the thresholds are constants no principle sets, and they would change the picture by them. Scene detection reads the picture to decide which frames to mix, and deciding what a picture shows is a tool's ([FRAMES-25](../FRAMES-25/SPEC.md)).

Always in linear light: [FRAMES-26](../FRAMES-26/SPEC.md#compositing) decides where every formula is computed, and a formula whose constants mean the same in both forms follows `compositing`. A dissolve between two storyline pictures follows it, and a mix of two frames of one clip is the same formula, so mixing light under `encoded` would make the two disagree in one sequence.

A default or a switch on the sequence, as DaVinci Resolve's project setting and After Effects' composition switch are: a switch that turns the mix on for every clip is a shorthand for writing the key on each, which a tool or a template writes, and a clip's value over a sequence's default would be two values for one fact on every clip.

Optical flow in the engine: it fits a motion field to two pictures and warps by it, and fitting a motion to what a picture shows is a tool's ([FRAMES-25](../FRAMES-25/SPEC.md)). A field per pixel and per frame is not a value a person or a tool writes as one fact. A tool writes interpolated media at the higher rate, a video or an image sequence, and the document names it with plain timing.

The mean of every frame a clip passes in an output frame, for speeds above 1: it is a box filter of the media over an exposure and needs a shutter, so at speed 0.25 under a shutter of 180 degrees an output frame would cover an eighth of a media frame and most output frames would show one sharp frame. It is blur of the motion inside media, which frames leaves out ([README](../README.md#what-frames-leaves-out)).

Media frames picked at each instant of a motion blur exposure: [FRAMES-29](../FRAMES-29/SPEC.md#alternatives-considered) sets it aside, and under a shutter shorter than a media frame most output frames would still show one frame.

The nearest frame in place of the frame whose interval holds m, as Final Cut Pro's Nearest Frame: [FRAMES-3](../FRAMES-3/SPEC.md) picks by the interval, and under the mix both frames show at their weights, so the choice between the two does not change the picture.

Clip motion read at m, between the motion of frame i and of frame i + 1, so that what is pinned to the clip moves with the mixed picture: [FRAMES-12](../FRAMES-12/SPEC.md) checks a quad on every frame a span covers because a quad between two good ones can fail, and a motion read between frames would reach instants no check covers. The frame every report names would also stop being the frame the motion is taken on.

## Notes

**Note.** The look is ghosting: an edge that moves between two frames shows twice, at the two weights. Premiere Pro, DaVinci Resolve and Final Cut Pro document it as the cost of their frame blending, and it is why the key is `false` by default: whether ghosting or stepping is worse depends on what the shot shows, which frames does not read ([FRAMES-25](../FRAMES-25/SPEC.md)).

**Note.** A clip at speed 1 of media at the sequence's frame rate whose `in` lies between two timestamps is mixed at one weight on every output frame, so the whole clip is softened. A clip of such media at speed 1 shows each frame sharp where `in` lies on a timestamp, which `probe --frames` prints.

**Note.** Media at another frame rate is mixed by an uneven cadence: 60 fps media in a 24 fps sequence shows a sharp frame and a half-mixed one in turn, and 29.97 fps media in a 30 fps sequence passes slowly through every weight. The rule snaps no weight to correct it.

**Note.** A clip motion or a corner pin with motion sits on frame i. Near w 1 the mixed picture is mostly frame i + 1, so what is pinned rides the weaker of the two pictures, and it lags the picture by up to one media frame. Over slowed footage with the key, a pinned title steps at the media's frame rate while the footage under it dissolves.

**Note.** A recording of variable frame rate that writes a frame only when its picture changes, as a screen recording does, can hold one frame for seconds. Under the key the next change fades in over that whole interval and shows before it happened, so such media is not suited to the key.

**Note.** A hold whose value lies between two timestamps freezes a mixed picture, and a looping clip's last output frames before the wrap mix in the frame after `out`, at most one frame interval of it.

**Note.** The cost: a clip with the key decodes the frames it decodes without it and at most one more, the frame after its last, at every speed, and plays reversed as without it. It is given a second picture on each output frame that mixes, so at speed 2.5 it is given half again as many pictures as without the key, and at speed 1 of media at the sequence's rate none more. The mix is drawn work: where it was measured, at half speed, where every other output frame mixes, `quartz` took twice as long to draw and `metal` a quarter longer, and at speed 2.5 both a third longer. A 1920 by 1080 source with the key holds two pictures, so the budget's `pictures` peaks at twice its peak without the key.
