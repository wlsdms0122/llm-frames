//
//  ThemeReporter.swift
//  Frames
//
//  Created by JSilver on 12/4/26.
//

// Plans a document and reports the theme its sequence resolves with as `theme` prints it: the document's theme merged
// over the one in effect where it is written, or the theme of the sequence nested at a place (FRAMES-22), or with
// `--faces` the faces of the pack fonts that theme's `font` list is set in. It stops wherever the plan does.
package struct ThemeReporter: Sendable {
    // MARK: - Property
    private let planner: DocumentPlanner

    // MARK: - Initializer
    package init(planner: DocumentPlanner) {
        self.planner = planner
    }

    // MARK: - Public
    package func theme(
        of document: JSONValue,
        theme: String? = nil,
        arguments: ArgumentFile? = nil,
        nested place: String? = nil
    ) throws -> JSONValue {
        try mergedTheme(of: document, theme: theme, arguments: arguments, nested: place).value
    }

    // `{"faces": [{family, name, file, weight, width, style}]}`: every face of each family of the theme's `font` list
    // that the pack the list is written in carries, as titles set in the list find them, each family's faces in the
    // order matching prefers among faces equal on every step. `family` is the name as the list writes it, `name` the
    // face's PostScript name, which picks it in a collection file, `weight` and `width` the weight class and the width
    // class (5 normal) the face's OS/2 table declares, and `style` `normal`, `italic` or `oblique`, as CSS reads it. A
    // family the pack does not carry is the machine's and is left out, and a list written in no pack gives none.
    package func faces(
        of document: JSONValue,
        theme: String? = nil,
        arguments: ArgumentFile? = nil,
        nested place: String? = nil
    ) throws -> JSONValue {
        try faces(of: mergedTheme(of: document, theme: theme, arguments: arguments, nested: place))
    }

    // The faces of the base theme, whose `font` list is written in no pack.
    package func baseFaces() throws -> JSONValue {
        try faces(of: .base)
    }

    // MARK: - Private
    private func mergedTheme(
        of document: JSONValue,
        theme: String?,
        arguments: ArgumentFile?,
        nested place: String?
    ) throws -> MergedTheme {
        let plan = try planner.plan(document, theme: theme, arguments: arguments)
        guard let place else { return plan.time.theme }
        guard let nested = plan.nestedPlan(at: place) else { throw AnalysisError.notNested(place: place) }

        return nested.time.theme
    }

    private func faces(of theme: MergedTheme) throws -> JSONValue {
        let families = theme.value(at: ["font"])?.arrayValue?.compactMap(\.stringValue) ?? []
        let faces = try planner.fonts.packFaces(of: families, inPack: theme.fontList.pack)

        return .object(JSONObject(members: [
            JSONMember(key: "faces", value: .array(faces.map { output(family: $0.family, face: $0.face) }))
        ]))
    }

    private func output(
        family: String,
        face: FontFace
    ) -> JSONValue {
        .object(JSONObject(members: [
            JSONMember(key: "family", value: .string(family)),
            JSONMember(key: "name", value: .string(face.name)),
            JSONMember(key: "file", value: .string(face.file)),
            JSONMember(key: "weight", value: .number(Double(face.weight.value))),
            JSONMember(key: "width", value: .number(Double(face.width))),
            JSONMember(key: "style", value: .string(face.style == .upright ? "normal" : face.style.rawValue))
        ]))
    }
}
