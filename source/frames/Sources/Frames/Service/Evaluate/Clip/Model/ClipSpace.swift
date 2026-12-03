//
//  ClipSpace.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// The coordinate space a clip's positions and areas are written in, at one instant. `transform` maps that space to
// output pixels of the list the clip is drawn in, the identity for an unparented clip; it is any affine map, as a
// parent may scale its axes apart and mirror. `frame` is the list's frame, what an adjustment without a mask covers,
// and `clock` the parent's media clock, which a clip with its motion on that media follows. The keyframes of such a
// clip are each brought back to the reference frame through its motion, so `area`, `point`, `points`, `masks` and
// `anchor` answer in the clip's values' coordinates, and `carried(by:at:)` is the space that maps those to output
// pixels: the motion, then this space's map. The motion is content, taken at T under motion blur (FRAMES-29). `areas`
// gives the clip areas of the clip drawn in the space at the instant, and a space without it takes a clip area as an
// empty rectangle at the origin.
struct ClipSpace: Sendable {
    // MARK: - Property
    let frame: Rectangle
    let transform: AffineTransform
    let clock: MediaClock?
    let areas: ClipAreaSampler?

    // MARK: - Initializer
    init(
        frame: Rectangle,
        transform: AffineTransform = .identity,
        clock: MediaClock? = nil,
        areas: ClipAreaSampler? = nil
    ) {
        self.frame = frame
        self.transform = transform
        self.clock = clock
        self.areas = areas
    }

    // MARK: - Public
    func area(
        of areas: CarriedValue<GeometryArea>,
        motion: ResolvedClipMotion?,
        at time: SampleTime
    ) -> Rectangle {
        let keyframes = self.areas?.rectangles(of: areas, at: time) ?? areas.mapValues(\.fixed)
        guard let motion, let clock else { return keyframes.value(at: time) }

        return motion.area(of: keyframes, on: clock, at: time)
    }

    func point(
        of points: CarriedValue<GeometryPoint>,
        motion: ResolvedClipMotion?,
        at time: SampleTime
    ) -> Point {
        let keyframes = sampled(points, at: time)
        guard let motion, let clock else { return keyframes.value(at: time) }

        return motion.point(of: keyframes, on: clock, at: time)
    }

    // A path's vertices at a time, each point as a point is, and each tangent as written or brought back by the
    // motion as an offset.
    func vertices(
        of vertices: [PathVertex<CarriedValue<GeometryPoint>, CarriedValue<Point>>],
        motion: ResolvedClipMotion?,
        at time: SampleTime
    ) -> [PathVertex<Point, Point>] {
        vertices.map { vertex in
            vertex.map(
                vertex: { point(of: $0, motion: motion, at: time) },
                tangent: { tangent in
                    guard let motion, let clock else { return tangent.value(at: time) }

                    return motion.offset(of: tangent, on: clock, at: time)
                }
            )
        }
    }

    func masks(
        of masks: [ResolvedMask],
        motion: ResolvedClipMotion?,
        at time: SampleTime
    ) -> [MaskSample] {
        let masks = areas.map { areas in masks.map { $0.taking(areas, at: time) } } ?? masks
        guard let motion, let clock else { return masks.map { $0.sampled(at: time) } }

        return motion.masks(of: masks, on: clock, at: time)
    }

    // A box clip's anchor point, its `position`.
    func anchor(
        of box: ResolvedBox,
        motion: ResolvedClipMotion?,
        at time: SampleTime
    ) -> Point {
        let anchors = sampled(box.position, at: time)
        guard let motion, let clock else { return anchors.value(at: time) }

        return motion.point(of: anchors, on: clock, at: time)
    }

    // The space with the clip areas of `clip`, the clip drawn in it.
    func drawing(
        _ clip: ResolvedClip,
        of sequence: ResolvedSequence
    ) -> ClipSpace {
        ClipSpace(frame: frame, transform: transform, clock: clock, areas: ClipAreaSampler(sequence: sequence, clip: clip))
    }

    func carried(
        by motion: ResolvedClipMotion?,
        at time: SampleTime
    ) -> ClipSpace {
        guard let motion, let clock else { return self }

        let carried = motion.transform(on: clock, at: time)
        return ClipSpace(
            frame: frame,
            transform: carried.concatenating(transform),
            clock: clock,
            areas: areas
        )
    }

    // MARK: - Private
    private func sampled(
        _ points: CarriedValue<GeometryPoint>,
        at time: SampleTime
    ) -> CarriedValue<Point> {
        areas?.points(of: points, at: time) ?? points.mapValues(\.fixed)
    }
}
