//
//  ShapeEvaluator.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

// The outset grows only the outline a shape draws: its anchor point, the space its children see and the fractions of
// its box its animation moves it by are taken on the box as written. A shape's lengths come out at its scale factor and
// not its parent's: its stroke width and shadow radius are written in output pixels, and the lengths its item's
// transform carries (outset, radius, shadow offset) at that size over the transform's length factor.
struct ShapeEvaluator: Sendable {
    // MARK: - Property
    // MARK: - Initializer
    init() { }

    // MARK: - Public
    // `composite` is how the clip's picture composites, its opacity multiplying the animation's.
    func items(
        of shape: ResolvedShape,
        clip: ResolvedClip,
        placed: ResolvedTransform,
        sample: ClipSample,
        composite: ResolvedComposite,
        in space: ClipSpace,
        at time: SampleTime
    ) -> [DisplayItem] {
        // A transform at scale 0 flattens the shape to a point, where its carried lengths cannot be kept, so it draws
        // nothing. In a sample of a frame with motion blur its item is there all the same, every carried length 0, since
        // whether an item is there is decided at T (FRAMES-29).
        guard
            let laid = laid(shape, clip: clip, placed: placed, sample: sample, in: space, at: time),
            let carried = laid.carried ?? (time.sample.isSample ? 0 : nil)
        else { return [] }

        let path = path(of: shape, geometry: laid.geometry, box: laid.box, carried: carried, sample: sample, at: time)

        return [DisplayItem(
            transform: laid.transform,
            opacity: laid.opacity * composite.opacity.opacity(at: time),
            blend: composite.blend,
            reveal: sample.animation.revealRectangle(wiping: receiverBox(of: path, carriedBy: laid.transform)),
            content: .path(path)
        )]
    }

    // At a scale of 0 every point lands on one, so the space's map stands in.
    func transform(
        of shape: ResolvedShape,
        clip: ResolvedClip,
        placed: ResolvedTransform,
        sample: ClipSample,
        in space: ClipSpace,
        at time: SampleTime
    ) -> AffineTransform {
        laid(shape, clip: clip, placed: placed, sample: sample, in: space, at: time)?.transform
            ?? space.carried(by: clip.parentMotion, at: time).transform
    }

    // The shape's box as written, before its outset, in the coordinates `transform(of:clip:placed:sample:in:at:)` carries: a
    // rect's or an ellipse's `[0, 0, w, h]` by `width` and `height`, and for one placed by its geometry its area or its
    // path's curve's box in the space it is written in. Nil for a box shape whose transform carries no box.
    func box(
        of shape: ResolvedShape,
        clip: ResolvedClip,
        placed: ResolvedTransform,
        sample: ClipSample,
        in space: ClipSpace,
        at time: SampleTime
    ) -> Rectangle? {
        laid(shape, clip: clip, placed: placed, sample: sample, in: space, at: time)?.box
    }

    // A rect or an ellipse given by `width` and `height` drawn flat in its box B, `[0, 0, w, h]` at the time, for a clip
    // with a corner pin (FRAMES-27 The key): its outline grown by its outset, its lengths carried by `plane`, the
    // transform B is drawn with. Nil for a shape placed by its geometry, and where `plane` flattens B outside a sample
    // of a frame with motion blur, in which every carried length is 0 there (FRAMES-29).
    func flat(
        _ shape: ResolvedShape,
        sample: ClipSample,
        plane: (Rectangle) -> AffineTransform,
        at time: SampleTime
    ) -> (box: Rectangle, path: PathItem)? {
        guard case let .box(width, height, outset) = shape.geometry else { return nil }

        let box = Rectangle(x: 0, y: 0, width: width.value(at: time), height: height.value(at: time))
        guard let carried = carried(by: plane(box), sample: sample) ?? (time.sample.isSample ? 0 : nil) else { return nil }

        let outline = box.grown(by: length(outset, at: time) * carried)
        let geometry: PathGeometry = shape.kind == .ellipse
            ? .ellipse(outline)
            : .rect(outline, radius: radius(shape.radius, at: time).scaled(by: carried))
        return (box, path(of: shape, geometry: geometry, box: box, carried: carried, sample: sample, at: time))
    }

    // What a shape's path draws carried by `transform`, its shadow included.
    func receiverBox(
        of path: PathItem,
        carriedBy transform: AffineTransform
    ) -> Rectangle {
        let drawn = path.drawnBounds(carriedBy: transform)
        guard let shadow = path.shadow else { return drawn }

        return drawn.union(shadow.castBounds(of: drawn))
    }

    // MARK: - Private
    private func path(
        of shape: ResolvedShape,
        geometry: PathGeometry,
        box: Rectangle,
        carried: Double,
        sample: ClipSample,
        at time: SampleTime
    ) -> PathItem {
        let factor = sample.lengthFactor
        let trim = shape.trim.value(at: time)

        return PathItem(
            geometry: geometry,
            fill: Paint(sampled: shape.fill.sampled(at: time, as: LookStructureTable.paint), box: box),
            stroke: PathStroke(
                sampled: shape.stroke.sampled(at: time, as: LookStructureTable.resolvedStroke),
                factor: factor,
                carried: carried,
                box: box,
                isSample: time.sample.isSample
            ),
            trim: Trim(start: min(max(trim.start, 0), 1), end: min(max(trim.end, 0), 1)),
            shadow: DropShadow(
                sampled: shape.shadow.sampled(at: time, as: LookStructureTable.shadow),
                factor: factor,
                carried: carried
            )
        )
    }

    // `opacity` is the animation's, which the clip's own multiplies where it is drawn. `carried` is what a length the
    // transform carries is multiplied by, nil where the transform flattens the plane;
    // the geometry then takes none. `box` is the shape's box as written, before its outset, in the geometry's
    // coordinates.
    private func laid(
        _ shape: ResolvedShape,
        clip: ResolvedClip,
        placed: ResolvedTransform,
        sample: ClipSample,
        in space: ClipSpace,
        at time: SampleTime
    ) -> (geometry: PathGeometry, box: Rectangle, transform: AffineTransform, opacity: Double, carried: Double?)? {
        let motionSpace = space.carried(by: clip.parentMotion, at: time)
        let geometry: (Double) -> PathGeometry
        let bounds: Rectangle
        let placement: GeometryPlacement
        switch shape.geometry {
        case let .box(width, height, outset):
            // A box shape's transform carries its box.
            return placed.box.map { box in
                laid(
                    shape,
                    width: width,
                    height: height,
                    outset: outset,
                    box: box,
                    clip: clip,
                    placed: placed,
                    sample: sample,
                    in: space,
                    at: time
                )
            }

        case let .area(area, outset, areaPlacement):
            bounds = space.area(of: area, motion: clip.parentMotion, at: time)
            placement = areaPlacement
            geometry = { [kind = shape.kind, corners = shape.radius] carried in
                let drawn = bounds.grown(by: length(outset, at: time) * carried)
                return kind == .ellipse ? .ellipse(drawn) : .rect(drawn, radius: radius(corners, at: time).scaled(by: carried))
            }

        case let .points(keyframes, isClosed, pointsPlacement):
            // The box is the curve's, as resolve lays it out.
            let vertices = space.vertices(of: keyframes, motion: clip.parentMotion, at: time)
            let path = BezierPath(vertices: vertices, isClosed: isClosed)
            bounds = path.bounds
            placement = pointsPlacement
            geometry = { _ in .path(path) }
        }

        let motion = sample.animation.motion
        let transform = AffineTransform(
            placing: bounds,
            anchor: placement.anchor,
            position: placement.position.map { space.point(of: $0, motion: clip.parentMotion, at: time) },
            scale: sample.ownScale,
            rotation: placed.rotation.value(at: time) + motion.value(of: .rotation),
            moved: Point(x: motion.value(of: .x) * bounds.width, y: motion.value(of: .y) * bounds.height)
        ).concatenating(motionSpace.transform)
        let carried = carried(by: transform, sample: sample)

        return (geometry(carried ?? 0), bounds, transform, motion.value(of: .opacity), carried)
    }

    // While the box changes size the anchor point stays the same fraction of it.
    private func laid(
        _ shape: ResolvedShape,
        width: KeyframeTrack<Double>,
        height: KeyframeTrack<Double>,
        outset: TimedValue,
        box: ResolvedBox,
        clip: ResolvedClip,
        placed: ResolvedTransform,
        sample: ClipSample,
        in space: ClipSpace,
        at time: SampleTime
    ) -> (geometry: PathGeometry, box: Rectangle, transform: AffineTransform, opacity: Double, carried: Double?) {
        let size = Size(width: width.value(at: time), height: height.value(at: time))
        let anchor = Point(
            x: box.size.width > 0 ? box.anchor.x * size.width / box.size.width : 0,
            y: box.size.height > 0 ? box.anchor.y * size.height / box.size.height : 0
        )
        let motionSpace = space.carried(by: clip.parentMotion, at: time)
        let point = motionSpace.transform.apply(to: space.anchor(of: box, motion: clip.parentMotion, at: time))
        let values = KeyframedValues(
            position: Point(x: point.x - anchor.x, y: point.y - anchor.y),
            scale: placed.scale.value(at: time),
            rotation: placed.rotation.value(at: time) + motionSpace.transform.rotation
        )
        let presentation = ItemPresentation(box: size, anchor: anchor, values: values, motion: sample.animation.motion)
        let carried = carried(by: presentation.transform, sample: sample)
        let box = Rectangle(x: 0, y: 0, width: size.width, height: size.height)
        let outline = box.grown(by: length(outset, at: time) * (carried ?? 0))
        let geometry: PathGeometry = shape.kind == .ellipse
            ? .ellipse(outline)
            : .rect(outline, radius: radius(shape.radius, at: time).scaled(by: carried ?? 0))

        return (geometry, box, presentation.transform, presentation.opacity, carried)
    }

    // A carried length at the clip's scale factor over the transform's length factor, nil where the transform
    // flattens the plane.
    private func carried(
        by transform: AffineTransform,
        sample: ClipSample
    ) -> Double? {
        let length = transform.lengthFactor
        guard length > 0 else { return nil }

        return sample.lengthFactor / length
    }

    private func length(
        _ value: TimedValue,
        at time: SampleTime
    ) -> Double {
        value.sampled(at: time, as: LookStructureTable.length).number ?? 0
    }

    private func radius(
        _ value: TimedValue,
        at time: SampleTime
    ) -> CornerRadii {
        value.sampled(at: time, as: LookStructureTable.radius).cornerRadii ?? .zero
    }
}
