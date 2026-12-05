//
//  MergedTheme+Text.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// The text styles a merged theme holds, as the typesetter takes them.
extension MergedTheme {
    // MARK: - Property
    // Where the theme's `font` list was written, in the pack of the theme that wrote it.
    var fontList: FontListOrigin {
        fontList(at: Place(components: [.key("font")]))
    }

    // MARK: - Initializer
    // MARK: - Public
    // Where a style's font list was written, its own or the theme's, in the pack of the theme that wrote it.
    func fontList(ofStyle name: String) -> FontListOrigin {
        guard style(named: name)["font"] != nil else { return fontList }

        return fontList(at: Place(components: [.key("styles"), .key(name), .key("font")]))
    }

    // A style's character attributes with its size multiplied by `scale`. A property it leaves out takes the plain
    // value: the theme `font`, regular, not italic, no tracking, kerned, no highlight or underline, and `mixed` and
    // `none`. Every style has a size, since the merged theme stopped on one without, and the typesetter stopped on a
    // name the theme does not hold.
    func characterStyle(
        named name: String,
        scale: Double
    ) -> CharacterStyle {
        characterStyle(of: style(named: name), scale: scale)
    }

    // `style` is a style with a title's `character` merged over it.
    func characterStyle(
        of style: JSONObject,
        scale: Double
    ) -> CharacterStyle {
        CharacterStyle(
            families: (style["font"] ?? value(at: ["font"]))?.arrayValue?.compactMap(\.stringValue) ?? [],
            weight: style["weight"].flatMap(FontWeight.init(written:)) ?? .regular,
            italic: style["italic"]?.boolValue ?? false,
            size: (style["size"]?.numberValue ?? 0) * scale,
            tracking: style["tracking"]?.numberValue ?? 0,
            isKerned: style["kerning"]?.stringValue != "none",
            features: (style["features"]?.objectValue?.members ?? []).compactMap { member in
                member.value.numberValue.flatMap { Int(exactly: $0) }.map { FontFeature(tag: member.key, value: $0) }
            },
            isHighlighted: style["highlight"]?.objectValue != nil,
            isUnderlined: style["underline"] == .bool(true) || style["underline"]?.objectValue != nil,
            textOrientation: style["textOrientation"]?.stringValue.flatMap(TextOrientation.init) ?? .mixed,
            textCombineUpright: style["textCombineUpright"]?.stringValue.flatMap(TextCombineUpright.init)
                ?? TextCombineUpright.none
        )
    }

    // A style's paragraph attributes with its lengths multiplied by `scale`. A property it leaves out takes the plain
    // value: a line height of 1.25 times its size, no background, `horizontal-tb` and no limit on lines, and `direction`
    // and `align` none, which the text's direction decides. A background leaves out the `background` colour, no padding
    // and no radius.
    func paragraphStyle(
        named name: String,
        scale: Double
    ) -> ParagraphStyle {
        let style = style(named: name)

        return paragraphStyle(of: style, size: style["size"]?.numberValue ?? 0, scale: scale)
    }

    // `style` is a style with a title's `paragraph` merged over it, and `size` the size its default line height
    // follows, in points.
    func paragraphStyle(
        of style: JSONObject,
        size: Double,
        scale: Double
    ) -> ParagraphStyle {
        ParagraphStyle(
            lineHeight: (style["lineHeight"]?.numberValue ?? defaultLineHeight(of: size)) * scale,
            background: style["background"]?.objectValue.map { box(of: $0, scale: scale) },
            writingMode: style["writingMode"]?.stringValue.flatMap(WritingMode.init) ?? .horizontalTopToBottom,
            direction: style["direction"]?.stringValue.flatMap(TextDirection.init),
            align: style["align"]?.stringValue.flatMap(TextAlignment.init),
            lines: style["lines"]?.numberValue.flatMap { Int(exactly: $0) }
        )
    }

    // The line height of text `size` points tall that no layer gives one, in points.
    func defaultLineHeight(of size: Double) -> Double {
        size * 1.25
    }

    // MARK: - Private
    private func fontList(at path: Place) -> FontListOrigin {
        FontListOrigin(place: place(of: path), kind: "theme", pack: pack(of: path))
    }

    // A background: without `color` the `background` colour, without `padding` or `radius` 0.
    private func box(
        of written: JSONObject,
        scale: Double
    ) -> TextBackground {
        let padding = written["padding"]?.arrayValue?.compactMap(\.numberValue) ?? [0, 0]

        return TextBackground(
            color: color(written["color"]?.stringValue ?? "background"),
            padding: Size(width: padding[1] * scale, height: padding[0] * scale),
            radius: (written["radius"].map(CornerRadii.init(written:)) ?? .zero).scaled(by: scale)
        )
    }
}
