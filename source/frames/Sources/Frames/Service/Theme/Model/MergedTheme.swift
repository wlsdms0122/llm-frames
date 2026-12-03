//
//  MergedTheme.swift
//  Frames
//
//  Created by JSilver on 11/15/26.
//

// A merged theme with the layers over the base theme it was merged from, weakest first, so that a value of it is
// reported where it was written. Its values read typed: the base theme holds every key read here, and the key tables,
// the merge's checks against the theme's structure and the reference checks let only these shapes through, so a value
// is always there and a value written reads. Lengths come back in points unless a length scale is given.
struct MergedTheme: Equatable, Sendable {
    // MARK: - Property
    static let base = MergedTheme(value: BaseTheme.value, layers: [])

    let value: JSONValue
    let layers: [ThemeLayer]

    var baseWidth: Double {
        number(at: ["baseWidth"])
    }

    var placementPadding: Double {
        number(at: ["placement", "padding"])
    }

    // The names of the styles the theme holds, in name order, which a stop on a name it lacks lists.
    var styleNames: [String] {
        (value(at: ["styles"])?.objectValue?.keys ?? []).sorted()
    }

    // The names of the shape styles the theme holds, in name order, which a stop on a name it lacks lists.
    var shapeStyleNames: [String] {
        (value(at: ["shapes"])?.objectValue?.keys ?? []).sorted()
    }

    // The names of the colours the theme holds, in name order, which a stop on a name it lacks lists.
    var colorNames: [String] {
        (value(at: ["colors"])?.objectValue?.keys ?? []).sorted()
    }

    // MARK: - Initializer
    init(
        value: JSONValue,
        layers: [ThemeLayer]
    ) {
        self.value = value
        self.layers = layers
    }

    // MARK: - Public
    // The length scale of a place `width` wide: theme lengths are points at `baseWidth`.
    func lengthScale(at width: Double) -> Double {
        width / baseWidth
    }

    // A colour is written as a hex colour, a `color()` value or the name of a theme colour, which the reference checks
    // found, and a theme colour is written out.
    func color(_ written: String) -> Color {
        guard !Self.isWrittenOut(written) else { return Color(written: written) }

        return value(at: ["colors", written])?.stringValue.map(Color.init(written:)) ?? .black
    }

    // Whether a colour written outside the theme, as in a preset, is a value or names a colour the theme holds.
    func isColor(_ written: String) -> Bool {
        Self.isWrittenOut(written) || value(at: ["colors", written]) != nil
    }

    // A colour a preset names, written out as `color(srgb r g b / a)`, which reads back to the same working value.
    // `place` is where the preset is chosen, and a name this theme does not hold stops there.
    func presetColor(
        _ written: String,
        place: Place,
        kind: PlaceKind
    ) throws -> String {
        guard isColor(written) else {
            throw ResolveError.unknownPresetColor(place: place, kind: kind, name: written, colors: colorNames)
        }

        return color(written).resolvedForm
    }

    // A shape style as the theme holds it, its lengths in points, or nil for a name the theme does not hold.
    func shapeStyle(named name: String) -> JSONObject? {
        value(at: ["shapes", name])?.objectValue
    }

    // Where a style places a title that gives no position, and how far it sits from the top or bottom edge, in points.
    func placement(ofStyle name: String) -> String? {
        value(at: ["styles", name, "placement"])?.stringValue
    }

    func offset(ofStyle name: String) -> Double? {
        value(at: ["styles", name, "offset"])?.numberValue
    }

    // A style as the theme holds it, its lengths in points, empty for a name it does not hold.
    func style(named name: String) -> JSONObject {
        value(at: ["styles", name])?.objectValue ?? JSONObject()
    }

    // The value at a path of keys, as the theme holds it, its lengths in points.
    func value(at path: [String]) -> JSONValue? {
        path.reduce(Optional(value)) { value, key in value?.objectValue?[key] }
    }

    // The strongest layer that holds the path wrote its value, or the last change to it. A path no layer holds is the
    // base theme's.
    func place(of path: Place) -> Place {
        guard let layer = layers.last(where: { holds($0.value, path.components[...]) }) else { return path }

        return layer.place.appending(path)
    }

    // The pack the strongest layer that holds the path is written in, nil for the base theme or a layer in no pack.
    func pack(of path: Place) -> String? {
        layers.last { holds($0.value, path.components[...]) }?.pack
    }

    // MARK: - Private
    // A hex colour or a `color()` value, where any other string names a theme colour.
    private static func isWrittenOut(_ written: String) -> Bool {
        written.hasPrefix("#") || written.hasPrefix("color(")
    }

    private func number(at path: [String]) -> Double {
        value(at: path)?.numberValue ?? 0
    }

    private func holds(
        _ value: JSONValue,
        _ components: ArraySlice<PlaceComponent>
    ) -> Bool {
        guard let component = components.first else { return true }

        switch (component, value) {
        case let (.key(key), .object(object)):
            guard let member = object[key] else { return false }

            return holds(member, components.dropFirst())

        case let (.index(index, _), .array(elements)):
            guard elements.indices.contains(index) else { return false }

            return holds(elements[index], components.dropFirst())

        default:
            return false
        }
    }
}
