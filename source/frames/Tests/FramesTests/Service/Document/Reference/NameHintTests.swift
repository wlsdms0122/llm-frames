//
//  NameHintTests.swift
//  FramesTests
//
//  Created by JSilver on 11/25/26.
//

import Testing

@testable import Frames

@Suite("NameHint Tests")
struct NameHintTests {
    // MARK: - Property
    // The names two packs hold in one folder, `frames` and `house`.
    private let packs = [
        "frames": ["frames/arrow", "frames/bar", "frames/circle", "frames/diamond", "frames/line-arrow", "frames/square"],
        "house": ["house/hook"]
    ]

    // MARK: - Initializer
    // MARK: - Test
    @Test(
        "a name of a pack that is there gets the nearest name that pack holds, where one is near, and its names",
        arguments: [
            ("frames/arow", "frames/arrow"),
            ("frames/circel", "frames/circle"),
            ("frames/line-arow", "frames/line-arrow"),
            ("house/hok", "house/hook")
        ]
    )
    func namesNearestInPack(
        name: String,
        nearest: String
    ) {
        // Given, When
        let sut = NameHint(name: name, kind: .preset(.head), packs: { packs.keys.sorted() }) { _, pack in packs[pack] }

        // Then
        let pack = String(name.split(separator: "/")[0])
        #expect(sut == .pack(pack: pack, names: packs[pack] ?? [], nearest: nearest, roles: []))
    }

    @Test("a name of a pack that is there and near none of its names gets its names alone", arguments: ["frames/dot", "frames/hook", "frames/a"])
    func listsPackWithoutNearest(name: String) {
        // Given, When
        let sut = NameHint(name: name, kind: .preset(.head), packs: { packs.keys.sorted() }) { _, pack in packs[pack] }

        // Then
        #expect(sut == .pack(pack: "frames", names: packs["frames"] ?? [], nearest: nil, roles: []))
    }

    @Test(
        "a name of a pack that is not there gets the nearest pack, where one is near, and the packs there are",
        arguments: [("frams/arrow", "frames"), ("hous/hook", "house"), ("mine/arrow", nil), ("film/arrow", nil)] as [(String, String?)]
    )
    func namesNearestPack(
        name: String,
        nearest: String?
    ) {
        // Given, When
        let sut = NameHint(name: name, kind: .preset(.head), packs: { packs.keys.sorted() }) { _, pack in packs[pack] }

        // Then
        let pack = String(name.split(separator: "/")[0])
        #expect(sut == .unknownPack(pack: pack, packs: ["frames", "house"], nearest: nearest))
    }

    @Test(
        "a name of another spelling gets the name frames ships that it is, or is near",
        arguments: [("circle", "frames/circle"), ("arow", "frames/arrow"), ("Bar", "frames/bar")]
    )
    func namesShipped(
        name: String,
        nearest: String
    ) {
        // Given, When
        let sut = NameHint(name: name, kind: .preset(.head), packs: { packs.keys.sorted() }) { _, pack in packs[pack] }

        // Then
        #expect(sut == .spelling(nearest: nearest))
    }

    @Test("a path, or another spelling near nothing frames ships, gets no name", arguments: ["/abs/arrow.json", "spiral", "frames/arrow/more"])
    func givesNoName(name: String) {
        // Given, When
        let sut = NameHint(name: name, kind: .preset(.head), packs: { packs.keys.sorted() }) { _, pack in packs[pack] }

        // Then
        #expect(sut == .spelling(nearest: nil))
    }

    @Test("the packs are listed only where the name's pack is not there")
    func listsPacksOnlyForUnknownPack() {
        // Given
        var listed = false

        // When
        _ = NameHint(name: "frames/arow", kind: .preset(.head), packs: { listed = true; return [] }) { _, pack in packs[pack] }

        // Then
        #expect(!listed)
    }

    @Test("of two names as near, the first in name order is named")
    func namesFirstOfTies() {
        // Given, When
        let sut = NameHint(name: "frames/bat", kind: .preset(.head), packs: { ["frames"] }) { _, _ in ["frames/bag", "frames/bar"] }

        // Then
        #expect(sut == .pack(pack: "frames", names: ["frames/bag", "frames/bar"], nearest: "frames/bag", roles: []))
    }

    @Test("the text names the nearest, then what the pack holds, the packs there are, or the rule for names")
    func writesText() {
        // Given
        let rule = "A preset is named <pack>/<name>"

        // When
        let pack = NameHint.pack(pack: "house", names: ["house/hook"], nearest: "house/hook", roles: []).text(name: "house/hok", things: "head presets", rule: rule)
        let empty = NameHint.pack(pack: "house", names: [], nearest: nil, roles: []).text(name: "house/hok", things: "head presets", rule: rule)
        let nearPack = NameHint.unknownPack(pack: "hous", packs: ["frames", "house"], nearest: "house").text(name: "house/hok", things: "head presets", rule: rule)
        let farPack = NameHint.unknownPack(pack: "mine", packs: ["frames", "house"], nearest: nil).text(name: "house/hok", things: "head presets", rule: rule)
        let noPacks = NameHint.unknownPack(pack: "mine", packs: [], nearest: nil).text(name: "house/hok", things: "head presets", rule: rule)
        let shipped = NameHint.spelling(nearest: "frames/circle").text(name: "house/hok", things: "head presets", rule: rule)
        let spelling = NameHint.spelling(nearest: nil).text(name: "house/hok", things: "head presets", rule: rule)

        // Then
        #expect(pack == #". Did you mean "house/hook"? The pack "house" holds the head presets house/hook"#)
        #expect(empty == #". The pack "house" holds no head presets"#)
        #expect(nearPack == #". Did you mean the pack "house"? There is no pack "hous", and the packs are frames, house"#)
        #expect(farPack == #". There is no pack "mine", and the packs are frames, house"#)
        #expect(noPacks == #". There is no pack "mine", and there are no packs"#)
        #expect(shipped == #". Did you mean "frames/circle"? A preset is named <pack>/<name>"#)
        #expect(spelling == ". A preset is named <pack>/<name>")
    }

    @Test(
        "a name looked up in a set known where it stands is hinted on its whole name, the first in name order of the nearest, and not where none is near",
        arguments: [
            ("acent", ["text", "background", "accent"], #". Did you mean "accent"?"#),
            ("logo-bg", ["logo_bg", "logo"], #". Did you mean "logo_bg"?"#),
            ("tont", ["tone", "tint"], #". Did you mean "tint"?"#),
            ("frames/arow", ["frames/arrow"], #". Did you mean "frames/arrow"?"#),
            ("arow", ["frames/arrow"], ""),
            ("ink", ["accent", "background", "shadow", "text"], ""),
            ("name", [], ""),
            ("rcet", ["ellipse", "path", "rect"], #". Did you mean "rect"?"#),
            ("hlod", ["fold", "hold"], #". Did you mean "hold"?"#),
            ("adjust", ["adjustment", "audio", "media", "null"], #". Did you mean "adjustment"?"#),
            ("adj", ["adjustment", "audio", "media", "null"], #". Did you mean "adjustment"?"#),
            ("rectangle", ["ellipse", "path", "rect"], #". Did you mean "rect"?"#),
            ("ad", ["adjustment", "audio", "media", "null"], ""),
            ("sat", ["saturation", "sharpen", "sepia"], #". Did you mean "saturation"?"#),
            ("sha", ["shadow", "shape"], ""),
            ("title", ["text", "style"], ""),
            ("frames/pop", ["frames/rise", "frames/zoom", "none"], ""),
            ("frames/zom", ["frames/rise", "frames/zoom", "none"], #". Did you mean "frames/zoom"?"#),
            ("c", ["a", "b"], ""),
            ("in", ["id", "kind"], ""),
            ("dp", ["dip", "wipe"], #". Did you mean "dip"?"#)
        ]
    )
    func suggestsWholeName(
        written: String,
        names: [String],
        suggestion: String
    ) {
        // Given, When
        let sut = NameHint.suggestion(for: written, among: names)

        // Then
        #expect(sut == suggestion)
    }

    @Test("a name the pack holds as other kinds names those kinds, in the order of the kinds, and not the kind asked")
    func namesOtherRoles() {
        // Given
        let held = { (kind: ReferenceKind) -> [String] in
            switch kind {
            case .preset(.transition): ["frames/fade", "frames/wipe"]
            case .preset(.animation): ["frames/fade", "frames/rise"]
            case .template: ["frames/fade"]
            default: []
            }
        }

        // When
        let sut = NameHint(name: "frames/fade", kind: .media, packs: { ["frames"] }) { kind, pack in
            pack == "frames" ? held(kind) : nil
        }

        // Then
        #expect(sut == .pack(pack: "frames", names: [], nearest: nil, roles: [.preset(.transition), .preset(.animation), .template]))
    }

    @Test("the text names each other kind the pack holds the name as and how it is written, before the nearest name")
    func writesRoles() {
        // Given
        let one = NameHint.pack(pack: "studio", names: ["studio/logo.png"], nearest: nil, roles: [.template])
        let two = NameHint.pack(pack: "frames", names: [], nearest: "frames/fades", roles: [.preset(.transition), .preset(.animation)])

        // When
        let oneText = one.text(name: "studio/intro", things: "media", rule: "")
        let twoText = two.text(name: "frames/fade", things: "head presets", rule: "")

        // Then
        #expect(oneText == #". "studio/intro" is a template of the pack "studio", written "media": {"kind": "template", "template": "studio/intro"}. The pack "studio" holds the media studio/logo.png"#)
        #expect(twoText == #". "frames/fade" is a transition preset of the pack "frames", written "transition": "frames/fade", and an animation preset, written "animation": "frames/fade". Did you mean "frames/fades"? The pack "frames" holds no head presets"#)
    }

    @Test(
        "each kind is written in the key or the object a document or a theme names it in",
        arguments: [
            (ReferenceKind.preset(.transition), #""transition": "p/n""#),
            (.preset(.animation), #""animation": "p/n""#),
            (.preset(.filter), #""filter": "p/n""#),
            (.preset(.audio), #""audioFilter": "p/n""#),
            (.preset(.head), #""start": "p/n" or "end": "p/n""#),
            (.tool, #"{"tool": "p/n", ...}"#),
            (.theme, #""theme": "p/n""#),
            (.template, #""media": {"kind": "template", "template": "p/n"}"#),
            (.lut, #"{"kind": "lut", "file": "p/n"}"#),
            (.media, #""media": "p/n""#)
        ]
    )
    func writesForms(
        kind: ReferenceKind,
        form: String
    ) {
        // Given
        let sut = kind

        // When
        let written = sut.form(of: "p/n")

        // Then
        #expect(written == form)
    }

    // MARK: - Private
}
