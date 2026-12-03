//
//  ResolvedValueReader+DisplayList.swift
//  Frames
//
//  Created by JSilver on 12/1/26.
//

// The values a display list holds beyond a resolved document's: a paint, a filter's entries and a `glyphs` item's runs.
extension ResolvedValueReader {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // A path item's fill or stroke paint: a colour, or a gradient its `kind` names, `linear` or `radial` of a radius 0
    // or more or a pair of semi-axes each 0 or more, its stops at least two `[offset, colour]` with offsets from 0 to 1
    // in order.
    func paint(_ value: PlacedJSONValue) throws -> Paint {
        guard value.value.objectValue != nil else { return .color(try color(value)) }

        let kinds = ["linear", "radial"]
        let name = try member("kind", of: value, kind: value.kind).name(among: kinds) { kinds.contains($0) ? $0 : nil }
        let body = try value.object(
            keys: ["kind"] + (name == "linear" ? ["from", "to", "stops"] : ["center", "radius", "stops"])
        )
        let shape: GradientShape
        if name == "linear" {
            shape = .linear(from: try point(body.member("from")), to: try point(body.member("to")))
        } else {
            shape = .radial(center: try point(body.member("center")), radius: try gradientRadius(body.member("radius")))
        }

        let list = try body.member("stops")
        let stops = try list.elements().map { element in
            let pair = try element.elements()
            guard pair.count == 2 else { throw element.wrongType("[offset, colour]") }

            return GradientStop(offset: try pair[0].number(), color: try color(pair[1]))
        }
        let offsets = stops.map(\.offset)
        guard
            stops.count >= 2,
            offsets.allSatisfy({ (0...1).contains($0) }),
            zip(offsets, offsets.dropFirst()).allSatisfy({ $0 <= $1 })
        else {
            throw DocumentError.invalidValue(
                place: list.place,
                kind: list.kind,
                reason: "a gradient has at least two stops, their offsets from 0 to 1 and in order"
            )
        }

        return .gradient(Gradient(shape: shape, stops: stops))
    }

    // A display list's filter, its entries `{ops, mix}`. `grainKeys` are the keys a `grain` may hold besides its
    // values: a display list's `seed`, which its reader reads.
    func filter(
        _ value: PlacedJSONValue,
        grainKeys: [String] = []
    ) throws -> [FilterEntry] {
        try value.elements().map { element in
            let entry = try element.object(keys: ["ops", "mix"])
            let mix = try entry.member("mix").number()
            guard (0...1).contains(mix) else { throw try entry.member("mix").wrongType("a number from 0 to 1") }

            return FilterEntry(
                operations: try entry.member("ops").elements().map { try operation($0, grainKeys: grainKeys) },
                mix: mix
            )
        }
    }

    func drawnRuns(_ value: PlacedJSONValue) throws -> [DrawnGlyphRun] {
        try value.elements().map(drawnRun)
    }

    // MARK: - Private
    // A display list's radial radius: a circle's radius, or an ellipse's semi-axes `[x, y]`, each 0 or more.
    private func gradientRadius(_ value: PlacedJSONValue) throws -> GradientRadius {
        guard value.value.arrayValue != nil else {
            guard try value.number() >= 0 else {
                throw DocumentError.invalidValue(place: value.place, kind: value.kind, reason: "a radius is 0 or more")
            }

            return .circle(try value.number())
        }

        let axes = try value.numbers(count: 2)
        guard axes.allSatisfy({ $0 >= 0 }) else {
            throw DocumentError.invalidValue(place: value.place, kind: value.kind, reason: "a radius's semi-axes are 0 or more")
        }

        return .ellipse(x: axes[0], y: axes[1])
    }

    private func drawnRun(_ value: PlacedJSONValue) throws -> DrawnGlyphRun {
        let run = try value.object(keys: [
            "file", "sha256", "face", "size", "sideways", "horizontalScale", "color", "stroke", "highlight", "underline",
            "glyphs"
        ])

        return DrawnGlyphRun(
            font: try pinned(run),
            face: try run.member("face").string(),
            size: try run.member("size").number(),
            isSideways: try run.member("sideways").bool(),
            horizontalScale: try run.member("horizontalScale").number(),
            color: try color(run.member("color")),
            stroke: try run.member("stroke").optional { value in
                let stroke = try value.object(keys: ["width", "color"])

                return TextStroke(width: try stroke.member("width").number(), color: try color(stroke.member("color")))
            },
            highlight: try run.member("highlight").optional { value in
                let highlight = try value.object(keys: ["rects", "radius", "color", "bands"])
                let rects = try highlight.member("rects").elements().map(rectangle)

                return DrawnHighlight(
                    rects: rects,
                    radius: try cornerRadii(highlight.member("radius")),
                    color: try color(highlight.member("color")),
                    bands: try bands(highlight.member("bands"), count: rects.count)
                )
            },
            underline: try run.member("underline").optional { value in
                let underline = try value.object(keys: ["rects", "color", "bands"])
                let rects = try underline.member("rects").elements().map(rectangle)

                return DrawnUnderline(
                    rects: rects,
                    color: try color(underline.member("color")),
                    bands: try bands(underline.member("bands"), count: rects.count)
                )
            },
            glyphs: try glyphs(run.member("glyphs"))
        )
    }
}
