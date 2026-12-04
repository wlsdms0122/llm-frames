//
//  FontFinder.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// Chooses the faces a character style's text is set in: for each family in its font list that the pack the list was
// written in carries or the machine has installed, in order, the face font matching gives for the style's weight and
// italic. The first is the style's face and the rest take the characters it lacks. A pack's fonts come before the
// machine's.
struct FontFinder: Sendable {
    // MARK: - Property
    private let shaper: any ShapingProvider
    private let library: ReferenceLibrary
    private let matcher = FaceMatcher()

    // MARK: - Initializer
    init(
        shaper: any ShapingProvider,
        library: ReferenceLibrary
    ) {
        self.shaper = shaper
        self.library = library
    }

    // MARK: - Public
    func faces(
        for style: CharacterStyle,
        from origin: FontListOrigin
    ) throws -> [FontFace] {
        let packFiles = try fontFiles(inPack: origin.pack)
        let faces = style.families.compactMap { family in
            let packed = self.faces(of: family, in: packFiles)
            let family = packed.isEmpty ? shaper.installedFaces(family: family) : packed

            return matcher.face(among: family, weight: style.weight, italic: style.italic)
        }
        guard !faces.isEmpty else {
            throw TextError.noFontFamily(place: origin.place, kind: origin.kind, families: style.families)
        }

        return faces
    }

    // The faces `faces(for:from:)` matches among for a font list written in `pack` that come from the pack: every face
    // of each family of `families` the pack carries, with the family as the list writes it, in the list's order and
    // then in the order matching prefers among faces equal on every step. A family the pack does not carry is the
    // machine's and gives none, as does a family written again and every family when `pack` is nil.
    func packFaces(
        of families: [String],
        inPack pack: String?
    ) throws -> [(family: String, face: FontFace)] {
        let packFiles = try fontFiles(inPack: pack)
        var seen: Set<String> = []

        return families.filter { seen.insert($0).inserted }.flatMap { family in
            matcher.tieOrdered(faces(of: family, in: packFiles)).map { (family: family, face: $0) }
        }
    }

    // MARK: - Private
    private func fontFiles(inPack pack: String?) throws -> [String] {
        try pack.map { try library.fontFiles(inPack: $0) } ?? []
    }

    private func faces(
        of family: String,
        in packFiles: [String]
    ) -> [FontFace] {
        packFiles.isEmpty ? [] : shaper.faces(family: family, in: packFiles)
    }
}
