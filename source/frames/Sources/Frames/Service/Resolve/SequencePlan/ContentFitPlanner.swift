//
//  ContentFitPlanner.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

import Foundation

// Measures a content-fit frame from a sequence planned in its measuring space, and moves what is written in that
// space onto the measured frame. Each clip's extent is its geometry at sequence time 0 without animation or transition
// motion, its parent's included, as evaluation carries it: a storyline picture's or media clip's box, a title's box
// with its highlights and underlines, and a shape's outline with its stroke, joins, caps and arrowheads. A solid fills
// the frame and an adjustment applies to it, so neither is measured, and nor is a clip used as a track matte, which is
// not drawn. A clip placed by its placement is placed on the frame, so neither it nor any clip placed from it, through
// a parent or a clip area, is measured, and it is placed on the measured frame in place of being moved.
struct ContentFitPlanner: Sendable {
    // MARK: - Property
    private let clipEvaluator = ClipEvaluator()
    private let shapeEvaluator = ShapeEvaluator()
    private let areaFinder = ClipAreaFinder()

    // MARK: - Initializer
    init() { }

    // MARK: - Public
    // `plan` is planned on a frame the size of its first storyline picture's box, and its storyline has a picture.
    func fitted(
        _ plan: SequencePlan,
        margin: Margin
    ) throws -> SequencePlan {
        let still = try self.still(ResolvedSequence(plan: plan, hashes: PlaceholderHasher()))
        let placed = placedOnFrame(plan)
        let extents = extents(of: still, without: placed)
        guard let union = extents.reduce(nil, { union, extent in union?.union(extent) ?? extent }) else {
            throw ResolveError.contentFitWithoutPicture(
                place: plan.time.sequence.place.appending(key: "format").appending(key: "size"),
                kind: .sequence
            )
        }

        let x0 = floor(union.x)
        let y0 = floor(union.y)
        let width = ceil(union.maxX) - x0 + margin.left + margin.right
        let height = ceil(union.maxY) - y0 + margin.top + margin.bottom
        let size = Size(width: (width / 2).rounded(.up) * 2, height: (height / 2).rounded(.up) * 2)
        let offset = Point(x: margin.left - x0, y: margin.top - y0)
        let format = FormatPlan(
            size: size,
            conform: plan.format.conform,
            background: plan.format.background,
            fps: plan.format.fps,
            duration: plan.format.duration,
            colorSpace: plan.format.colorSpace,
            peak: plan.format.peak,
            compositing: plan.format.compositing,
            shutter: plan.format.shutter,
            margin: margin
        )

        return SequencePlan(
            time: plan.time,
            format: format,
            storyline: plan.storyline.map { moved($0, by: offset) },
            clips: plan.clips.indices.map { index in
                plan.clips[index].isInOutputPixels
                    ? moved(plan.clips[index], in: plan.time.clips[index].space, by: offset, onto: format.frame)
                    : plan.clips[index]
            },
            sound: plan.sound,
            audioFilter: plan.audioFilter
        )
    }

    // MARK: - Private
    // The sequence as content fit measures it: no clip animates and no storyline clip transitions.
    private func still(_ sequence: ResolvedSequence) -> ResolvedSequence {
        ResolvedSequence(
            format: sequence.format,
            storyline: ResolvedStoryline(entries: sequence.storyline.entries.map { $0.with(transition: nil) }),
            clips: sequence.clips.map { $0.with(animation: .none) },
            audio: sequence.audio,
            audioFilter: sequence.audioFilter
        )
    }

    // The places of the clips that depend on the frame: a clip placed by its placement, and a clip parented to one that
    // does or whose geometry takes the box of one through a clip area. Parents and clip areas hold no cycle, so the
    // walk ends.
    private func placedOnFrame(_ plan: SequencePlan) -> Set<String> {
        let clips = plan.time.clips
        let written = plan.time.sequence.storyline.flatMap(\.connected) + plan.time.sequence.clips
        let named = written.map(areaFinder.named(by:))
        var isPlaced = plan.clips.map { clip in
            if case let .box(box) = clip.placement { box.placement != nil } else { false }
        }
        var isGrowing = true
        while isGrowing {
            isGrowing = false
            for index in clips.indices where !isPlaced[index] {
                let isParentPlaced = if case let .clip(parent, _) = clips[index].parent {
                    isPlaced[parent]
                } else {
                    false
                }
                let isAreaPlaced = named[index].contains { id in
                    clips.indices.contains { isPlaced[$0] && clips[$0].id == id }
                }
                guard isParentPlaced || isAreaPlaced else { continue }

                isPlaced[index] = true
                isGrowing = true
            }
        }

        return Set(clips.indices.filter { isPlaced[$0] }.map { clips[$0].place.description })
    }

    // The extent of every measured clip at sequence time 0, in the measuring space, `placed` naming the places of the
    // clips that depend on the frame. A storyline picture with a corner pin covers the quadrilateral of its four
    // points.
    private func extents(
        of sequence: ResolvedSequence,
        without placed: Set<String>
    ) -> [Rectangle] {
        let parents = ParentEvaluator(sequence: sequence)
        let storyline = sequence.storyline.entries.compactMap { entry -> Rectangle? in
            guard case let .media(media) = entry.content else { return nil }

            switch media.picture.placement {
            case let .cornerPin(pin):
                return Rectangle(bounding: pin.points.mapValues { $0.sampled(\.fixed) }.value(at: SampleTime(0)).corners)

            case let .transform(box, _, _):
                let rectangle = Rectangle(x: 0, y: 0, width: box.size.width, height: box.size.height)
                return bounds(of: rectangle, by: entry.presentation(at: SampleTime(0)).transform)
            }
        }
        let clips = sequence.clips.filter { !sequence.isMatte($0) && !placed.contains($0.place) }.compactMap { clip in
            extent(of: clip, in: parents.space(of: clip, at: SampleTime(0)))
        }

        return storyline + clips
    }

    private func extent(
        of clip: ResolvedClip,
        in space: ClipSpace
    ) -> Rectangle? {
        switch clip.content {
        case let .picture(.title(text), _, _):
            // The child map places the title's box at the time, and its glyphs item lies in its text box inside it.
            let time = SampleTime(0)
            let transform = text.textBoxInBox(at: time)
                .concatenating(clipEvaluator.childTransform(of: clip, in: space, at: time))
            return GlyphsItem(text: text, factor: 1, at: time).filledRects()
                .map { bounds(of: $0, by: transform) }
                .reduce(nil) { union, extent in union?.union(extent) ?? extent }

        case let .picture(.media(media), placement, _):
            guard case let .transform(placed) = placement, placed.box != nil else { return nil }

            // The child map carries the media's crop onto the box.
            let transform = clipEvaluator.childTransform(of: clip, in: space, at: SampleTime(0))
            let drawn = clip.crop(of: media, at: SampleTime(0))
            return bounds(of: drawn, by: transform)

        case let .picture(.shape(shape), .transform(transform), composite):
            return extent(of: shape, transform: transform, composite: composite, clip: clip, in: space)

        case .picture(.shape, .cornerPin, _):
            // A shape its corner pin places is not measured, as a media clip one places is not.
            return nil

        case .adjustment, .null:
            return nil
        }
    }

    // What a shape draws after its transform, without its shadow. A shape at scale 0 draws nothing, so it is not
    // measured.
    private func extent(
        of shape: ResolvedShape,
        transform: ResolvedTransform,
        composite: ResolvedComposite,
        clip: ResolvedClip,
        in space: ClipSpace
    ) -> Rectangle? {
        let sample = ClipSample(clip: clip, at: SampleTime(0))
        let items = shapeEvaluator.items(
            of: shape,
            clip: clip,
            placed: transform,
            sample: sample,
            composite: composite,
            in: space,
            at: SampleTime(0)
        )
        guard let item = items.first, case let .path(path) = item.content else { return nil }

        return path.drawnBounds(carriedBy: item.transform, under: item.transform)
    }

    private func bounds(
        of rectangle: Rectangle,
        by transform: AffineTransform
    ) -> Rectangle {
        let corners = transform.apply(toCornersOf: rectangle)
        let xs = corners.map(\.x)
        let ys = corners.map(\.y)
        let minX = xs.min() ?? rectangle.x
        let minY = ys.min() ?? rectangle.y
        return Rectangle(
            x: minX,
            y: minY,
            width: (xs.max() ?? rectangle.maxX) - minX,
            height: (ys.max() ?? rectangle.maxY) - minY
        )
    }

    // A storyline picture's box or corner pin moves with the content. A solid fills the measured frame.
    private func moved(
        _ content: StorylineContent,
        by offset: Point
    ) -> StorylineContent {
        guard case let .media(media, picture) = content else { return content }

        let placement: StorylinePlacement = switch picture.placement {
        case let .transform(box, scale, rotation):
            .transform(
                box: ClipBox(
                    size: box.size,
                    position: box.position.map { $0.map { moved($0, by: offset) } },
                    anchor: box.anchor
                ),
                scale: scale,
                rotation: rotation
            )

        case let .cornerPin(pin):
            .cornerPin(ClipCornerPin(size: pin.size, points: pin.points.map { $0.map { moved($0, by: offset) } }))
        }

        return .media(media, picture: picture.with(placement: placement))
    }

    // A mask moves with the content only where it is in the clip's parent's space: an adjustment's, or a shape's placed
    // by its geometry. A title's or a box shape's is in its box and a media clip's in its media. A clip area moves with
    // the clip it names. `frame` is the measured frame.
    private func moved(
        _ geometry: ClipGeometry,
        in space: OwnSpace,
        by offset: Point,
        onto frame: Rectangle
    ) -> ClipGeometry {
        let appearance = geometry.appearance
        return geometry.with(
            placement: geometry.placement.map { moved($0, by: offset, onto: frame) },
            mask: space == .parent
                ? geometry.mask?.map { mask in
                    mask.carried(
                        area: { area, _, _ in moved(area, by: offset) },
                        point: { point, _, _ in moved(point, by: offset) },
                        tangent: { tangent, _ in tangent },
                        scale: { _ in 1 }
                    )
                }
                : geometry.mask,
            appearance: appearance.with(
                drawing: moved(appearance.drawing, by: offset),
                shape: appearance.shape.map { shape in shape.with(geometry: moved(shape.geometry, by: offset)) }
            )
        )
    }

    // A corner pin moves with the content, and a box is moved or placed on `frame` by `placed(_:by:onto:)`.
    private func moved(
        _ placement: ClipBoxPlacement,
        by offset: Point,
        onto frame: Rectangle
    ) -> ClipBoxPlacement {
        switch placement {
        case let .box(box):
            .box(placed(box, by: offset, onto: frame))

        case let .cornerPin(pin):
            .cornerPin(ClipCornerPin(size: pin.size, points: pin.points.map { $0.map { moved($0, by: offset) } }))
        }
    }

    // A shape's area, a path's points and a position move with the content, and a clip area with the clip it names. A
    // path's tangents are offsets, which a move leaves as they are. A box shape's box is in its clip's placement.
    private func moved(
        _ geometry: ShapeGeometryPlan,
        by offset: Point
    ) -> ShapeGeometryPlan {
        switch geometry {
        case .box:
            geometry

        case let .area(area, outset, position, anchor):
            .area(moved(area, by: offset), outset: outset, position: moved(position, by: offset), anchor: anchor)

        case let .points(points, isClosed, position, anchor):
            .points(
                points.map { vertex in
                    vertex.map(vertex: { $0.mapValues { $0.map { moved($0, by: offset) } } }, tangent: { $0 })
                },
                isClosed: isClosed,
                position: moved(position, by: offset),
                anchor: anchor
            )
        }
    }

    // A null's area and position move as a shape's do. A picture's geometry is in its shape or its clip's placement,
    // and a sound draws nothing.
    private func moved(
        _ drawing: ClipDrawing,
        by offset: Point
    ) -> ClipDrawing {
        switch drawing {
        case .picture, .sound, .null(.box):
            drawing

        case let .null(.area(area, position, anchor)):
            .null(.area(moved(area, by: offset), position: moved(position, by: offset), anchor: anchor))
        }
    }

    private func moved(
        _ area: PropertyValue<AreaValue>,
        by offset: Point
    ) -> PropertyValue<AreaValue> {
        area.map { area in area.map { moved($0, by: offset) } }
    }

    private func moved(
        _ position: PropertyValue<GeometryPoint>?,
        by offset: Point
    ) -> PropertyValue<GeometryPoint>? {
        position?.map { $0.map { moved($0, by: offset) } }
    }

    // A box placed by its position moves with the content, and one placed by its placement is placed on the frame.
    private func placed(
        _ box: ClipBox,
        by offset: Point,
        onto frame: Rectangle
    ) -> ClipBox {
        guard let placement = box.placement else {
            return ClipBox(
                size: box.size,
                position: box.position.map { $0.map { moved($0, by: offset) } },
                anchor: box.anchor
            )
        }

        let position = placement.position(of: box.size, anchor: box.anchor, in: frame)
        return ClipBox(size: box.size, position: .value(.point(position)), anchor: box.anchor, placement: placement)
    }

    private func moved(
        _ point: Point,
        by offset: Point
    ) -> Point {
        Point(x: point.x + offset.x, y: point.y + offset.y)
    }

    private func moved(
        _ rectangle: Rectangle,
        by offset: Point
    ) -> Rectangle {
        let origin = moved(Point(x: rectangle.x, y: rectangle.y), by: offset)
        return Rectangle(x: origin.x, y: origin.y, width: rectangle.width, height: rectangle.height)
    }
}
