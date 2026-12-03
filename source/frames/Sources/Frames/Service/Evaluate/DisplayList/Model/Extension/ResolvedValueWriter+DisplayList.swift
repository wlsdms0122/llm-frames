//
//  ResolvedValueWriter+DisplayList.swift
//  Frames
//
//  Created by JSilver on 12/1/26.
//

// The values a display list holds beyond a resolved document's: a paint, a filter's entries and a `glyphs` item's runs.
extension ResolvedValueWriter {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // A path item's fill or stroke paint: a colour, or a gradient its `kind` names, its stops `[offset, colour]`.
    func paint(_ paint: Paint) -> JSONValue {
        switch paint {
        case let .color(color):
            return self.color(color)

        case let .gradient(gradient):
            let stops = JSONMember(key: "stops", value: .array(gradient.stops.map { stop in
                .array([.number(stop.offset), color(stop.color)])
            }))
            let (name, members) = switch gradient.shape {
            case let .linear(from, to):
                ("linear", [JSONMember(key: "from", value: point(from)), JSONMember(key: "to", value: point(to)), stops])

            case let .radial(center, radius):
                (
                    "radial",
                    [JSONMember(key: "center", value: point(center)), JSONMember(key: "radius", value: self.radius(radius)), stops]
                )
            }

            return .object(JSONObject(members: [JSONMember(key: "kind", value: .string(name))] + members))
        }
    }

    // A radial gradient's radius: a circle's as a number, and an ellipse's semi-axes as `[x, y]`.
    func radius(_ radius: GradientRadius) -> JSONValue {
        switch radius {
        case let .circle(radius):
            .number(radius)

        case let .ellipse(x, y):
            numbers([x, y])
        }
    }

    // A display list's filter: each entry its ops, each `kind` followed by its values with a LUT's file pinned and a
    // `grain`'s `seed`, the number of the output frame it is drawn in, then its `mix`.
    func filter(
        _ entries: [FilterEntry],
        seed: Int
    ) -> JSONValue {
        .array(entries.map { entry in
            let operations = JSONValue.array(entry.operations.map { operation in
                let members = members(of: operation)
                guard case .grain = operation else { return .object(JSONObject(members: members)) }

                return .object(JSONObject(members: members + [JSONMember(key: "seed", value: .number(Double(seed)))]))
            })
            return .object(JSONObject(members: [
                JSONMember(key: "ops", value: operations),
                JSONMember(key: "mix", value: .number(entry.mix))
            ]))
        })
    }

    // A `glyphs` item's runs at one instant, each with its colour and stroke.
    func drawnRuns(_ runs: [DrawnGlyphRun]) -> JSONValue {
        .array(runs.map { run in
            .object(JSONObject(members: pinned(run.font) + [
                JSONMember(key: "face", value: .string(run.face)),
                JSONMember(key: "size", value: .number(run.size)),
                JSONMember(key: "sideways", value: .bool(run.isSideways)),
                JSONMember(key: "horizontalScale", value: .number(run.horizontalScale)),
                JSONMember(key: "color", value: color(run.color)),
                JSONMember(key: "stroke", value: run.stroke.map(stroke) ?? .null),
                JSONMember(key: "highlight", value: run.highlight.map { highlight in
                    .object(JSONObject(members: [
                        JSONMember(key: "rects", value: .array(highlight.rects.map(rectangle))),
                        JSONMember(key: "radius", value: cornerRadii(highlight.radius)),
                        JSONMember(key: "color", value: color(highlight.color)),
                        JSONMember(key: "bands", value: bands(highlight.bands))
                    ]))
                } ?? .null),
                JSONMember(key: "underline", value: run.underline.map { underline in
                    .object(JSONObject(members: [
                        JSONMember(key: "rects", value: .array(underline.rects.map(rectangle))),
                        JSONMember(key: "color", value: color(underline.color)),
                        JSONMember(key: "bands", value: bands(underline.bands))
                    ]))
                } ?? .null),
                JSONMember(key: "glyphs", value: glyphs(run.glyphs))
            ]))
        })
    }

    // MARK: - Private
}
