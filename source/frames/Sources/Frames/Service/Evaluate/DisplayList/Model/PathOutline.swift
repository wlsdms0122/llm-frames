//
//  PathOutline.swift
//  Frames
//
//  Created by JSilver on 11/18/26.
//

import Foundation

// The outline of a path's geometry in y-down coordinates, clockwise in them from a fixed start, which trim fractions
// count from: a rect from the start of its top edge after the top left corner's arc, an ellipse from its
// top, a path from its first vertex along its vertices, the closing segment last. Segments of no length are left out,
// so every segment has a direction.
package struct PathOutline: Equatable, Sendable {
    // MARK: - Property
    package let isClosed: Bool
    package let length: Double
    package let start: Point
    package let segments: [OutlineSegment]
    // Each segment's length and the distance along the outline to its start, in the order of `segments`.
    package let lengths: [Double]
    package let offsets: [Double]

    // MARK: - Initializer
    package init(_ geometry: PathGeometry) {
        let segments: [OutlineSegment]
        let start: Point
        let isClosed: Bool
        switch geometry {
        case let .rect(rectangle, radius):
            let frame = Self.standardized(rectangle)
            let corners = radius.fitted(to: Size(width: frame.width, height: frame.height))
            segments = Self.segments(of: frame, radius: corners)
            start = Point(x: frame.x + corners.topLeft, y: frame.y)
            isClosed = true

        case let .ellipse(rectangle):
            let frame = Self.standardized(rectangle)
            let radii = Size(width: frame.width / 2, height: frame.height / 2)
            segments = [.arc(center: frame.center, radii: radii, start: -.pi / 2, sweep: 2 * .pi)]
            start = Point(x: frame.center.x, y: frame.y)
            isClosed = true

        case let .path(path):
            let ends = path.isClosed ? path.vertices + path.vertices.prefix(1) : path.vertices
            segments = zip(ends, ends.dropFirst()).map { OutlineSegment.joining($0.0, $0.1) }
            start = path.vertices.first?.vertex ?? Point(x: 0, y: 0)
            isClosed = path.isClosed
        }

        let measured = segments.map { segment in (segment, segment.length) }.filter { _, length in length > 0 }
        self.init(isClosed: isClosed, start: start, segments: measured.map(\.0), lengths: measured.map(\.1))
    }

    private init(
        isClosed: Bool,
        start: Point,
        segments: [OutlineSegment],
        lengths: [Double]
    ) {
        var offsets: [Double] = []
        var length = 0.0
        for segmentLength in lengths {
            offsets.append(length)
            length += segmentLength
        }

        self.isClosed = isClosed
        self.start = start
        self.segments = segments
        self.lengths = lengths
        self.offsets = offsets
        self.length = length
    }

    // MARK: - Public
    // The outline carried by a map that does not flatten the plane, segment by segment, so its distances correspond
    // to this one's through `distance(_:onto:)`. A mirroring map turns its direction on the output.
    package func carried(by transform: AffineTransform) -> PathOutline {
        let carried = segments.map { $0.carried(by: transform) }
        return PathOutline(
            isClosed: isClosed,
            start: transform.apply(to: start),
            segments: carried,
            lengths: carried.map(\.length)
        )
    }

    // The distance along `other`, this outline carried or the one this was carried from, to the point this outline
    // reaches at `distance`.
    package func distance(
        _ distance: Double,
        onto other: PathOutline
    ) -> Double {
        guard distance < length else { return other.length }

        for index in segments.indices where index < other.segments.count {
            if distance < offsets[index] + lengths[index] {
                let along = other.segments[index].distance(distance - offsets[index], from: segments[index])
                return other.offsets[index] + along
            }
        }

        return other.length
    }

    package func point(at distance: Double) -> Point {
        guard let found = segment(at: distance, leaving: true) else { return start }

        return found.segment.point(at: distance - found.offset)
    }

    // The unit direction of travel at a distance: of the segment leaving it, or with `leaving` false of the one
    // arriving at it, which differ at a corner.
    package func direction(
        at distance: Double,
        leaving: Bool
    ) -> Point {
        guard let found = segment(at: distance, leaving: leaving) else { return Point(x: 0, y: 0) }

        return found.segment.direction(at: distance - found.offset)
    }

    // The heads of a stroke drawn along the outline, the start's first (FRAMES-20 Arrowheads). Each has its tip at its
    // end of the stroke and the middle of its base on the stroke its length back along it, its axis the chord between
    // them and its size that chord over its length.
    package func arrowheads(of drawn: DrawnStroke) -> [Arrowhead] {
        [startHead(of: drawn), endHead(of: drawn)].compactMap { $0 }
    }

    // Where the line between the heads starts and ends along the outline: each head stops it its inset back from its
    // tip, at the size the head is drawn.
    package func lineStart(of drawn: DrawnStroke) -> Double {
        drawn.start(along: length) + (startHead(of: drawn)?.inset ?? 0)
    }

    package func lineEnd(of drawn: DrawnStroke) -> Double {
        drawn.end(along: length) - (endHead(of: drawn)?.inset ?? 0)
    }

    // The convex parts of what a stroke's line draws along the outline that lie past the outline grown by half the
    // stroke's width, each by its corners in order: the points of its miter joins and the ends of its square caps. A
    // round or bevelled join and a round or butt cap lie within that grown outline. Its heads are `arrowheads(of:)`.
    package func overhangs(
        of stroke: PathStroke,
        drawn: DrawnStroke
    ) -> [[Point]] {
        guard drawn.isDrawn, length > 0 else { return [] }

        let lineStart = lineStart(of: drawn)
        let lineEnd = lineEnd(of: drawn)
        guard drawn.isWhole || lineEnd > lineStart else { return [] }

        let half = stroke.width / 2
        // A cusp turns back by half a circle, past the miter limit, so it is bevelled and adds nothing here.
        let joins = stroke.join == .miter
            ? corners(drawnBy: drawn).compactMap { corner in miter(at: corner, half: half) }
            : []
        let first = direction(at: lineStart, leaving: true)
        let caps = stroke.cap == .square && !drawn.isWhole
            ? [
                cap(at: lineStart, outward: Point(x: -first.x, y: -first.y), half: half),
                cap(at: lineEnd, outward: direction(at: lineEnd, leaving: false), half: half)
            ]
            : []

        return joins + caps
    }

    // The corners the drawn line turns at (FRAMES-20 Direction at a point), in order along it, each with the directions
    // it arrives and leaves by: the joints between segments whose directions there differ and the cusps inside
    // segments. A whole closed outline has every one, the joint at its start included, and a drawn piece those strictly
    // between its line's ends.
    package func corners(drawnBy drawn: DrawnStroke) -> [(point: Point, arriving: Point, leaving: Point)] {
        let lineStart = lineStart(of: drawn)
        let lineEnd = lineEnd(of: drawn)
        var corners: [(distance: Double, point: Point, arriving: Point, leaving: Point)] = []
        for (index, segment) in segments.enumerated() {
            for cusp in segment.cusps {
                let leaving = cusp.leaving
                let arriving = Point(x: -leaving.x, y: -leaving.y)
                corners.append((offsets[index] + cusp.distance, cusp.point, arriving, leaving))
            }
            let end = offsets[index] + lengths[index]

            let isLast = index == segments.count - 1
            guard !isLast || isClosed else { continue }

            let next = segments[isLast ? 0 : index + 1]
            let arriving = segment.direction(at: lengths[index])
            let leaving = next.direction(at: 0)
            // A rounded corner's arc meets its edges in directions that differ only by rounding, and is smooth.
            guard arriving.x * leaving.x + arriving.y * leaving.y < 1 - 1e-9 else { continue }

            corners.append((end, next.point(at: 0), arriving, leaving))
        }

        return corners
            .filter { corner in drawn.isWhole || (corner.distance > lineStart && corner.distance < lineEnd) }
            .map { corner in (corner.point, corner.arriving, corner.leaving) }
    }

    // MARK: - Private
    // The rectangle with a size of no sign, covering the same points.
    private static func standardized(_ rectangle: Rectangle) -> Rectangle {
        Rectangle(
            x: min(rectangle.x, rectangle.x + rectangle.width),
            y: min(rectangle.y, rectangle.y + rectangle.height),
            width: abs(rectangle.width),
            height: abs(rectangle.height)
        )
    }

    // Top edge, top right corner, right edge and so on round to the top left corner, each corner an arc of its own
    // radius, which `radius` has already fitted to the frame.
    private static func segments(
        of frame: Rectangle,
        radius: CornerRadii
    ) -> [OutlineSegment] {
        let minX = frame.x
        let minY = frame.y
        let maxX = frame.maxX
        let maxY = frame.maxY
        let corner = { (x: Double, y: Double, radius: Double, start: Double) in
            OutlineSegment.arc(
                center: Point(x: x, y: y),
                radii: Size(width: radius, height: radius),
                start: start,
                sweep: .pi / 2
            )
        }
        let topLeft = radius.topLeft
        let topRight = radius.topRight
        let bottomRight = radius.bottomRight
        let bottomLeft = radius.bottomLeft

        return [
            .line(from: Point(x: minX + topLeft, y: minY), to: Point(x: maxX - topRight, y: minY)),
            corner(maxX - topRight, minY + topRight, topRight, -.pi / 2),
            .line(from: Point(x: maxX, y: minY + topRight), to: Point(x: maxX, y: maxY - bottomRight)),
            corner(maxX - bottomRight, maxY - bottomRight, bottomRight, 0),
            .line(from: Point(x: maxX - bottomRight, y: maxY), to: Point(x: minX + bottomLeft, y: maxY)),
            corner(minX + bottomLeft, maxY - bottomLeft, bottomLeft, .pi / 2),
            .line(from: Point(x: minX, y: maxY - bottomLeft), to: Point(x: minX, y: minY + topLeft)),
            corner(minX + topLeft, minY + topLeft, topLeft, .pi)
        ]
    }

    // The segment that holds a distance, with the distance at its start. At the joint of two segments `leaving` takes
    // the second and otherwise the first.
    private func segment(
        at distance: Double,
        leaving: Bool
    ) -> (segment: OutlineSegment, offset: Double)? {
        for index in segments.indices {
            let end = offsets[index] + lengths[index]
            if leaving ? distance < end : distance <= end { return (segments[index], offsets[index]) }
        }

        return segments.indices.last.map { index in (segments[index], offsets[index]) }
    }

    // A miter join outside its corner, from the corner by the ends of both segments' stroke edges to the miter's point,
    // nil where the outline goes straight on or the miter passes the limit and is bevelled.
    private func miter(
        at corner: (point: Point, arriving: Point, leaving: Point),
        half: Double
    ) -> [Point]? {
        let (point, arriving, leaving) = corner
        let turn = arriving.x * leaving.x + arriving.y * leaving.y
        // The sine of half the angle between the two segments, whose inverse is the miter's length in stroke widths.
        let sine = ((1 + turn) / 2).squareRoot()
        let outside = Point(x: arriving.x - leaving.x, y: arriving.y - leaving.y)
        let size = (outside.x * outside.x + outside.y * outside.y).squareRoot()
        guard sine * StrokeJoin.miterLimit >= 1, size > 0 else { return nil }

        let reach = half / sine
        let tip = Point(x: point.x + outside.x / size * reach, y: point.y + outside.y / size * reach)
        let edge = { (direction: Point) in
            let normal = Point(x: -direction.y, y: direction.x)
            let side = normal.x * outside.x + normal.y * outside.y > 0 ? half : -half
            return Point(x: point.x + normal.x * side, y: point.y + normal.y * side)
        }

        return [point, edge(arriving), tip, edge(leaving)]
    }

    // A square cap at a distance along the outline: the stroke's width across, half of it past the end along
    // `outward`, the unit direction away from the drawn line.
    private func cap(
        at distance: Double,
        outward: Point,
        half: Double
    ) -> [Point] {
        let end = point(at: distance)
        let along = Point(x: outward.x * half, y: outward.y * half)
        let across = Point(x: -along.y, y: along.x)

        return [
            Point(x: end.x + across.x, y: end.y + across.y),
            Point(x: end.x + across.x + along.x, y: end.y + across.y + along.y),
            Point(x: end.x - across.x + along.x, y: end.y - across.y + along.y),
            Point(x: end.x - across.x, y: end.y - across.y)
        ]
    }

    private func startHead(of drawn: DrawnStroke) -> Arrowhead? {
        head(drawn.startHead, of: drawn, at: drawn.start(along: length), isStart: true)
    }

    private func endHead(of drawn: DrawnStroke) -> Arrowhead? {
        head(drawn.endHead, of: drawn, at: drawn.end(along: length), isStart: false)
    }

    // The head `end` draws at a distance along the outline, nil where it draws none: the head whose tip is that point
    // and whose base is the point its length back along the outline, nil too where the two are one, since its size is
    // the chord between them over its length.
    private func head(
        _ end: StrokeEnd,
        of drawn: DrawnStroke,
        at distance: Double,
        isStart: Bool
    ) -> Arrowhead? {
        let unit = drawn.unit(of: end, along: length)
        guard let head = end.head, length > 0, unit > 0 else { return nil }

        let along = head.length * unit
        let tip = point(at: distance)
        let base = point(at: isStart ? distance + along : distance - along)
        let chord = Point(x: tip.x - base.x, y: tip.y - base.y)
        let size = hypot(chord.x, chord.y)
        guard size > 0 else { return nil }

        return Arrowhead(
            head: head,
            tip: tip,
            axis: Point(x: chord.x / size, y: chord.y / size),
            scale: size / head.length
        )
    }
}
