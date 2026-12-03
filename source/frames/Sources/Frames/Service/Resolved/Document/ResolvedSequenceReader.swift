//
//  ResolvedSequenceReader.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// Reads a resolved sequence as `ResolvedSequenceWriter` writes it: its format, its storyline, its other clips, every
// source of sound and its own audio filter. A nested document in place of a file is read as a sequence of its own. Which keys an entry
// holds follows from what it is, so a key resolve writes only for another kind of entry stops by its name.
struct ResolvedSequenceReader: Sendable {
    // MARK: - Property
    static let keys = ["kind", "format", "storyline", "clips", "audio", "audioFilter"]

    // The keys every clips entry may hold besides what it draws.
    private static let clipKeys = [
        "place", "id", "kind", "start", "end", "uncovered", "lane", "storyline", "parent", "size", "position", "anchor",
        "cornerPin", "crop", "mask", "trackMatte", "motion", "opacity", "scale", "rotation", "blend", "motionBlur",
        "animation"
    ]

    // The keys of anything drawn, which an adjustment does not hold.
    private static let drawnKeys = ["cornerPin", "scale", "rotation"]

    // The keys of how a picture is drawn and composited, which a null does not hold.
    private static let pictureKeys = ["lane", "cornerPin", "crop", "mask", "trackMatte", "opacity", "blend"]

    // The keys of every kind of content, which a clip is first checked against before its own kind is known.
    private static let contentKeys = [
        "title", "area", "width", "height", "points", "closed", "outset", "radius", "trim", "fill",
        "stroke", "adjust", "media", "in", "origin", "out", "speed", "loop", "timeRemap", "filter", "conform", "colorSpace",
        "toneMap", "frameBlending", "border", "shadow"
    ]

    private static let shapeKeys = [
        "area", "width", "height", "points", "closed", "outset", "radius", "trim", "fill", "stroke", "shadow"
    ]

    // The kinds a storyline entry is of, as its document names them.
    private static let storylineKinds = ["media", "solid"]

    // The kinds a clips entry is of, as its document names them.
    private static let kinds = ["media", "title"] + ShapeKind.allCases.map(\.rawValue) + ["adjustment", "null"]

    private let values = ResolvedValueReader()

    // MARK: - Initializer
    init() { }

    // MARK: - Public
    // A document, with `extraKeys` beside a sequence's own: `resolved` on the outermost one.
    func document(
        _ value: PlacedJSONValue,
        extraKeys: [String] = []
    ) throws -> ResolvedSequence {
        let kind = try values.documentKind(value)

        return try sequence(value.object(kind: kind, keys: Self.keys + extraKeys))
    }

    func sequence(_ object: PlacedJSONObject) throws -> ResolvedSequence {
        let format = try format(object.member("format"))
        let writtenStoryline = try object.member("storyline").elements()
        let storyline = try writtenStoryline.map { try self.storyline($0, format: format) }
        let written = try object.member("clips").elements()
        let clips = try written.map(clip)
        try checkParents(of: clips, places: written.map(\.place), storyline: storyline)
        try checkMotionMedia(
            of: clips,
            places: written.map(\.place),
            storyline: storyline,
            storylinePlaces: writtenStoryline.map(\.place)
        )
        // Evaluation follows each track matte chain to its end and draws its clips, so the checks of resolve hold here.
        try TrackMatteFinder().check(
            zip(storyline, writtenStoryline).map { entry, value in TrackMatteLink(entry: entry, place: value.place) }
                + zip(clips, written).map { clip, value in
                    TrackMatteLink(clip: clip, place: value.place, kind: kind(of: clip))
                }
        )

        return ResolvedSequence(
            format: format,
            storyline: ResolvedStoryline(entries: storyline),
            clips: clips,
            audio: try object.member("audio").elements().map(sound),
            audioFilter: try values.timed(object.member("audioFilter"), as: LookStructureTable.resolvedAudioFilter)
        )
    }

    // MARK: - Private
    // Evaluation follows each parent chain to its end, so a parent that names no clip with a picture of the sequence,
    // or a chain that comes back to itself, stops here as it does in resolve. Audio clips are not among the clips.
    private func checkParents(
        of clips: [ResolvedClip],
        places: [Place],
        storyline: [ResolvedStorylineClip]
    ) throws {
        let parents = try clips.indices.map { index -> Int? in
            guard let id = clips[index].parent, !storyline.contains(where: { $0.id == id }) else { return nil }
            guard let parent = clips.firstIndex(where: { $0.id == id }) else {
                throw ResolveError.unknownParent(
                    place: places[index].appending(key: "parent"),
                    kind: kind(of: clips[index]),
                    id: id,
                    ids: storyline.compactMap(\.id) + clips.compactMap(\.id)
                )
            }

            return parent
        }

        let chain = ClipChain(next: parents)
        for index in clips.indices {
            guard let cycle = chain.cycle(from: index) else { continue }

            throw ResolveError.parentCycle(
                place: places[cycle[0]].appending(key: "parent"),
                kind: kind(of: clips[cycle[0]]),
                ids: cycle.map { clips[$0].id ?? clips[$0].place }
            )
        }
    }

    // Evaluation moves a clip with `motion` by its motion on the clock of the motion's media, its own or its parent's
    // as the clip decides, so a motion that pins other media stops here, where only the reader can see it.
    private func checkMotionMedia(
        of clips: [ResolvedClip],
        places: [Place],
        storyline: [ResolvedStorylineClip],
        storylinePlaces: [Place]
    ) throws {
        for (entry, place) in zip(storyline, storylinePlaces) {
            guard let motion = entry.picture.motion else { continue }
            guard case let .media(shown) = entry.content, case let .pinned(media) = shown.media, motion.media == media else {
                throw motionMediaMismatch(at: place, isOnParentMedia: false)
            }
        }

        for (clip, place) in zip(clips, places) {
            guard let motion = clip.motion else { continue }

            if let media = clip.ownMotionMedia {
                guard motion.media == media else { throw motionMediaMismatch(at: place, isOnParentMedia: false) }
            } else {
                guard motion.media == pinnedMedia(of: clip.parent, clips: clips, storyline: storyline) else {
                    throw motionMediaMismatch(at: place, isOnParentMedia: true)
                }
            }
        }
    }

    private func motionMediaMismatch(
        at place: Place,
        isOnParentMedia: Bool
    ) -> DocumentError {
        .invalidValue(
            place: place.appending(key: "motion").appending(key: "media"),
            kind: "motion",
            reason: isOnParentMedia
                ? "the clip has its motion on its parent's media, so its motion pins the media its parent shows"
                : "the clip has its motion on its own media, so its motion pins the media the clip shows"
        )
    }

    // The pinned media of the storyline entry or clip with the id, nil for none or for one without pinned media.
    private func pinnedMedia(
        of id: String?,
        clips: [ResolvedClip],
        storyline: [ResolvedStorylineClip]
    ) -> PinnedMedia? {
        guard let id else { return nil }

        let content: ResolvedMediaContent? = if let entry = storyline.first(where: { $0.id == id }) {
            if case let .media(media) = entry.content { media.media } else { nil }
        } else if case let .picture(.media(media), _, _) = clips.first(where: { $0.id == id })?.content {
            media.media
        } else {
            nil
        }
        guard case let .pinned(media) = content else { return nil }

        return media
    }

    private func kind(of clip: ResolvedClip) -> PlaceKind {
        .genericClip(clip.storyline == nil ? .sequence : .connected)
    }

    private func format(_ value: PlacedJSONValue) throws -> ResolvedFormat {
        let format = try value.object(
            kind: "format",
            keys: ["size", "fps", "duration", "background", "conform", "colorSpace", "peak", "compositing", "motionBlur"]
        )
        let colorSpace = try format.member("colorSpace").name(among: VocabularyTable.colorSpaces, ColorSpace.init)

        return ResolvedFormat(
            size: try values.size(format.member("size")),
            fps: try format.member("fps").number(),
            duration: try duration(format.member("duration")),
            background: try values.color(format.member("background")),
            conform: try conform(format.member("conform")),
            colorSpace: colorSpace,
            peak: try peak(format.member("peak"), colorSpace: colorSpace),
            compositing: try format.member("compositing").name(among: VocabularyTable.compositings, Compositing.init),
            shutter: try shutter(format.member("motionBlur"))
        )
    }

    // The shutter with every key, each within its range: the angle above 0 and at most 720, the phase from minus the
    // angle to 0, and the samples per frame a whole number from 2 to 256.
    private func shutter(_ value: PlacedJSONValue) throws -> Shutter {
        let shutter = try value.object(kind: "motion blur", keys: ["shutterAngle", "shutterPhase", "samplesPerFrame"])
        let angle = try shutter.member("shutterAngle")
        let phase = try shutter.member("shutterPhase")
        let samples = try shutter.member("samplesPerFrame")
        let shutterAngle = try angle.number()
        guard Shutter.angles.contains(shutterAngle) else {
            throw DocumentError.invalidValue(
                place: angle.place,
                kind: angle.kind,
                reason: "a shutter angle lies \(Shutter.angles.description), found \(angle.value.written)"
            )
        }

        let shutterPhase = try phase.number()
        let phases = Shutter.phases(under: shutterAngle)
        guard phases.contains(shutterPhase) else {
            throw DocumentError.invalidValue(
                place: phase.place,
                kind: phase.kind,
                reason: "a shutter phase lies from \(JSONValue.number(-shutterAngle).written) to 0, found \(phase.value.written)"
            )
        }

        let samplesPerFrame = try samples.integer()
        guard Shutter.samples.contains(Double(samplesPerFrame)) else {
            throw DocumentError.invalidValue(
                place: samples.place,
                kind: samples.kind,
                reason: "samples per frame lie from 2 to 256, found \(samples.value.written)"
            )
        }

        return Shutter(angle: shutterAngle, phase: shutterPhase, samplesPerFrame: samplesPerFrame)
    }

    // A `rec2100-pq` sequence's mastering peak, from 400 to 10000 cd/m², and null in any other space.
    private func peak(
        _ value: PlacedJSONValue,
        colorSpace: ColorSpace
    ) throws -> Double? {
        guard colorSpace == .rec2100PQ else {
            guard value.isNull else {
                throw DocumentError.invalidValue(
                    place: value.place,
                    kind: value.kind,
                    reason: "only a rec2100-pq sequence has a peak, so it is null in a \(colorSpace.rawValue) one"
                )
            }

            return nil
        }

        let peak = try value.number()
        guard (400...10000).contains(peak) else {
            throw DocumentError.invalidValue(
                place: value.place,
                kind: value.kind,
                reason: "a peak lies from 400 to 10000 cd/m², found \(value.value.written)"
            )
        }

        return peak
    }

    // The sequence end, above 0: a nested sequence holds its media time inside `[0, duration)`.
    private func duration(_ value: PlacedJSONValue) throws -> Double {
        let duration = try value.number()
        guard duration > 0 else {
            throw DocumentError.invalidValue(
                place: value.place,
                kind: value.kind,
                reason: "a sequence's duration is above 0, found \(value.value.written)"
            )
        }

        return duration
    }

    // An entry is of kind `media` or `solid`. An entry with media has a corner pin, and a solid has none. A solid's
    // `media`, `colorSpace`, `toneMap`, `frameBlending` and `timeRemap` are null, and an entry with media has `color`
    // null. An entry with a corner pin has `size`, and its `position`, `anchor`, `scale` and `rotation` are null. A
    // solid fills the frame of `format`, so the keys of its picture hold the frame's picture, as the writer writes them.
    private func storyline(
        _ value: PlacedJSONValue,
        format: ResolvedFormat
    ) throws -> ResolvedStorylineClip {
        let keys = [
            "place", "id", "kind", "media", "color", "colorSpace", "toneMap", "frameBlending", "in", "out", "speed",
            "timeRemap", "start", "end", "size", "position", "anchor", "cornerPin", "crop", "mask", "trackMatte", "motion",
            "opacity", "scale", "rotation", "blend", "motionBlur", "filter", "radius", "border", "shadow", "transition"
        ]
        let kind = try value.object(kind: "storyline clip", keys: keys).member("kind")
            .name(among: Self.storylineKinds) { Self.storylineKinds.contains($0) ? $0 : nil }
        let isMedia = kind == "media"
        let entry = try value.object(kind: "storyline clip", keys: keys.filter { isMedia || $0 != "cornerPin" })
        for otherKey in isMedia ? ["color"] : ["media", "frameBlending", "timeRemap"] {
            let other = try entry.member(otherKey)
            guard other.isNull else {
                throw DocumentError.invalidValue(
                    place: other.place,
                    kind: other.kind,
                    reason: "an entry of kind \(kind) has no \(otherKey), so it is null, found \(other.value.written)"
                )
            }
        }
        let start = try entry.member("start").number()
        let picture = ResolvedStorylinePicture(
            placement: try placement(of: entry, cornerPin: isMedia ? try cornerPin(of: entry) : nil),
            crop: try values.crops(entry.member("crop")),
            mask: try values.masks(entry.member("mask")),
            trackMatte: try entry.member("trackMatte").optional(trackMatte),
            motion: try entry.member("motion").optional(motion),
            filter: try values.timed(entry.member("filter"), as: LookStructureTable.resolvedFilter),
            opacity: try values.numbers(entry.member("opacity")),
            blend: try entry.member("blend").string(),
            radius: try values.timed(entry.member("radius"), as: LookStructureTable.radius),
            border: try values.timed(entry.member("border"), as: LookStructureTable.border, kind: "border"),
            shadow: try values.timed(entry.member("shadow"), as: LookStructureTable.shadow, kind: "shadow")
        )
        let content: ResolvedStorylineContent
        if isMedia {
            let media = try self.media(entry.member("media"))
            let reading = try reading(of: entry, media: media)
            content = .media(ResolvedStorylineMedia(
                media: media,
                colorSpace: reading.colorSpace,
                isToneMapped: reading.isToneMapped,
                isFrameBlended: try frameBlending(of: entry, media: media),
                timeRemap: try entry.member("timeRemap").optional(values.numbers),
                picture: picture
            ))
        } else {
            try checkNoReading(of: entry)
            let solid = ResolvedSolid(
                color: try values.keyframes(entry.member("color"), read: values.color),
                size: format.size,
                conform: format.conform
            )
            guard picture == solid.picture(at: start) else {
                throw DocumentError.invalidValue(
                    place: entry.place,
                    kind: entry.kind,
                    reason: "a solid fills its frame, so its entry holds the frame's picture, found another"
                )
            }
            content = .solid(solid)
        }

        return ResolvedStorylineClip(
            place: try entry.member("place").string(),
            id: try entry.member("id").optional { try $0.string() },
            content: content,
            in: try entry.member("in").number(),
            out: try entry.member("out").number(),
            speed: try entry.member("speed").number(),
            start: start,
            end: try entry.member("end").number(),
            isMotionBlurred: try entry.member("motionBlur").bool(),
            transition: try entry.member("transition").optional(transition)
        )
    }

    // What a clip draws decides the keys it holds: its content's, then a corner pin, scale and rotation for anything but
    // an adjustment, and how a picture is drawn and composited for anything but a null. Only a media clip's `crop` is
    // other than null. A shape or a null without `size` is placed by its geometry, and its `position` and `anchor` are its
    // own, and an adjustment whose `size`, `position` and `anchor` are null applies over the whole frame. A title and a
    // media clip have `size`. A clip with a corner pin has `size`, and its `position`, `anchor`, `scale` and `rotation`
    // are null, and a path, placed by its points, has none.
    private func clip(_ value: PlacedJSONValue) throws -> ResolvedClip {
        let written = try value.object(kind: "clip", keys: Self.clipKeys + Self.contentKeys)
        let kind = try written.member("kind").name(among: Self.kinds) { Self.kinds.contains($0) ? $0 : nil }
        let contentKeys = contentKeys(of: written, kind: kind)
        let isTransformed = kind != "adjustment"
        let isNull = kind == "null"
        let clip = try value.object(
            kind: "clip",
            keys: Self.clipKeys.filter { key in
                (isTransformed || !Self.drawnKeys.contains(key)) && (!isNull || !Self.pictureKeys.contains(key))
            } + contentKeys
        )
        let size = try clip.member("size")
        let position = try clip.member("position")
        let anchor = try clip.member("anchor")
        let shape = ShapeKind(rawValue: kind)
        let isPlacedByGeometry = shape != nil || isNull
        let cornerPin = isTransformed && !isNull ? try cornerPin(of: clip) : nil
        if shape == .path, cornerPin != nil {
            let written = try clip.member("cornerPin")
            throw DocumentError.invalidValue(
                place: written.place,
                kind: written.kind,
                reason: "a path is placed by its points, so its corner pin is null, found \(written.value.written)"
            )
        }
        let box: ResolvedBox? = if
            cornerPin != nil || size.isNull && (isPlacedByGeometry || !isTransformed && position.isNull && anchor.isNull)
        {
            nil
        } else {
            try box(size: size, position: position, anchor: anchor)
        }
        let composite = {
            ResolvedComposite(
                lane: try clip.member("lane").integer(),
                opacity: try values.numbers(clip.member("opacity")),
                blend: try clip.member("blend").string(),
                mask: try values.masks(clip.member("mask")),
                trackMatte: try clip.member("trackMatte").optional(trackMatte)
            )
        }
        let content: ResolvedClipContent
        if isTransformed {
            let transform = {
                ResolvedTransform(
                    box: box,
                    scale: try values.scales(clip.member("scale")),
                    rotation: try values.numbers(clip.member("rotation"))
                )
            }
            if isNull {
                content = .null(try null(clip, transform: try transform()))
            } else {
                let placement: ResolvedPicturePlacement = if let cornerPin {
                    .cornerPin(cornerPin)
                } else {
                    .transform(try transform())
                }
                let picture = try picture(of: clip, kind: kind, shape: shape, isPlacedByBox: box != nil || cornerPin != nil)
                content = .picture(picture, placement, try composite())
            }
        } else {
            let filter = try values.timed(clip.member("adjust"), as: LookStructureTable.resolvedFilter)
            content = .adjustment(filter, box, try composite())
        }

        if !isNull, kind != "media" {
            let crop = try clip.member("crop")
            guard crop.isNull else {
                throw DocumentError.invalidValue(
                    place: crop.place,
                    kind: crop.kind,
                    reason: "only a media clip has a crop, so a \(kind)'s crop is null, found \(crop.value.written)"
                )
            }
        }

        return ResolvedClip(
            place: try clip.member("place").string(),
            id: try clip.member("id").optional { try $0.string() },
            content: content,
            start: try clip.member("start").number(),
            end: try clip.member("end").number(),
            uncovered: try clip.member("uncovered").elements().map { try values.range($0) },
            storyline: try clip.member("storyline").optional { try $0.integer() },
            parent: try clip.member("parent").optional { try $0.string() },
            motion: try clip.member("motion").optional(motion),
            isMotionBlurred: try clip.member("motionBlur").bool(),
            animation: try values.animation(clip.member("animation"))
        )
    }

    // A storyline entry without a corner pin is placed by its box, scale and rotation.
    private func placement(
        of entry: PlacedJSONObject,
        cornerPin: ResolvedCornerPin?
    ) throws -> ResolvedStorylinePlacement {
        if let cornerPin {
            return .cornerPin(cornerPin)
        }

        return .transform(
            box: ResolvedBox(
                size: try values.size(entry.member("size")),
                position: .keyframes(try values.keyframes(entry.member("position")) { GeometryPoint.point(try values.point($0)) }),
                anchor: try values.point(entry.member("anchor"))
            ),
            scale: try values.scales(entry.member("scale")),
            rotation: try values.numbers(entry.member("rotation"))
        )
    }

    // A corner pin is keyframes of four points, and the box it places has a size and no other placement.
    private func cornerPin(of clip: PlacedJSONObject) throws -> ResolvedCornerPin? {
        let written = try clip.member("cornerPin")
        guard !written.isNull else { return nil }

        let points = try values.carriedValue(written) { value in
            let points = try value.elements()
            guard points.count == 4 else { throw value.wrongType("four points") }

            return GeometryQuad(corners: try points.map { try values.geometryPoint($0) })
        }
        for key in ["position", "anchor", "scale", "rotation"] {
            let value = try clip.member(key)
            guard value.isNull else {
                throw DocumentError.invalidValue(
                    place: value.place,
                    kind: value.kind,
                    reason: "a clip with a corner pin is placed by it, so its \(key) is null, found \(value.value.written)"
                )
            }
        }

        return ResolvedCornerPin(size: try values.size(clip.member("size")), points: points)
    }

    // The keys of a title, a shape, a null, an adjustment or a media clip, a media clip timed when it has `origin`.
    private func contentKeys(
        of clip: PlacedJSONObject,
        kind: String
    ) -> [String] {
        switch kind {
        case "title":
            return ["title"]

        case "null":
            return ["area", "width", "height"]

        case "adjustment":
            return ["adjust"]

        case "media":
            let timing = clip.contains("origin") ? ["in", "origin", "out", "speed", "loop", "timeRemap"] : []

            return ["media"] + timing + [
                "filter", "conform", "colorSpace", "toneMap", "frameBlending", "radius", "border", "shadow"
            ]

        default:
            return Self.shapeKeys
        }
    }

    private func picture(
        of clip: PlacedJSONObject,
        kind: String,
        shape: ShapeKind?,
        isPlacedByBox: Bool
    ) throws -> ResolvedPicture {
        if let shape {
            return .shape(try self.shape(clip, kind: shape, isPlacedByBox: isPlacedByBox))
        }
        if kind == "title" {
            return .title(try values.text(clip.member("title")))
        }

        let timing = clip.contains("origin") ? try self.timing(of: clip) : nil
        let media = try self.media(clip.member("media"))
        let reading = try reading(of: clip, media: media)

        return .media(ResolvedMediaClip(
            media: media,
            colorSpace: reading.colorSpace,
            isToneMapped: reading.isToneMapped,
            isFrameBlended: try frameBlending(of: clip, media: media),
            timing: timing,
            filter: try values.timed(clip.member("filter"), as: LookStructureTable.resolvedFilter),
            crop: try values.crops(clip.member("crop")),
            appearance: ResolvedMediaAppearance(
                conform: try conform(clip.member("conform")),
                radius: try values.timed(clip.member("radius"), as: LookStructureTable.radius),
                border: try values.timed(clip.member("border"), as: LookStructureTable.border, kind: "border"),
                shadow: try values.timed(clip.member("shadow"), as: LookStructureTable.shadow, kind: "shadow")
            )
        ))
    }

    // A null's geometry as a rect's: its `width` and `height` with a box, and its area,
    // which carries its position and its anchor point, without one.
    private func null(
        _ clip: PlacedJSONObject,
        transform: ResolvedTransform
    ) throws -> ResolvedNull {
        let geometry: NullGeometry = if transform.box != nil {
            .box(width: try values.numbers(clip.member("width")), height: try values.numbers(clip.member("height")))
        } else {
            .area(
                try values.carriedValue(clip.member("area"), read: values.geometryArea),
                placement: try placement(of: clip)
            )
        }

        return ResolvedNull(geometry: geometry, transform: transform)
    }

    // A shape's geometry, then how it is drawn: a path by its points, a rect or an ellipse with a box by its
    // `width` and `height`, and one without by its area. One placed by its geometry carries its position and its
    // anchor point.
    private func shape(
        _ clip: PlacedJSONObject,
        kind: ShapeKind,
        isPlacedByBox: Bool
    ) throws -> ResolvedShape {
        let geometry: ShapeGeometry = if kind == .path {
            .points(
                try clip.member("points").elements().map { try values.vertex($0) },
                isClosed: try clip.member("closed").bool(),
                placement: try placement(of: clip)
            )
        } else if isPlacedByBox {
            .box(
                width: try values.numbers(clip.member("width")),
                height: try values.numbers(clip.member("height")),
                outset: try values.timed(clip.member("outset"), as: LookStructureTable.length)
            )
        } else {
            .area(
                try values.carriedValue(clip.member("area"), read: values.geometryArea),
                outset: try values.timed(clip.member("outset"), as: LookStructureTable.length),
                placement: try placement(of: clip)
            )
        }

        return ResolvedShape(
            kind: kind,
            geometry: geometry,
            radius: try values.timed(clip.member("radius"), as: LookStructureTable.radius),
            trim: try values.keyframes(clip.member("trim")) { value in
                let ends = try value.numbers()
                guard ends.count == 2 else { throw value.wrongType("[a, b]") }

                return Trim(start: ends[0], end: ends[1])
            },
            fill: try values.timed(clip.member("fill"), as: LookStructureTable.paint),
            stroke: try values.stroke(clip.member("stroke")),
            shadow: try values.timed(clip.member("shadow"), as: LookStructureTable.shadow, kind: "shadow")
        )
    }

    private func box(
        size: PlacedJSONValue,
        position: PlacedJSONValue,
        anchor: PlacedJSONValue
    ) throws -> ResolvedBox {
        ResolvedBox(
            size: try values.size(size),
            position: try values.carriedValue(position) { try values.geometryPoint($0) },
            anchor: try values.point(anchor)
        )
    }

    private func placement(of clip: PlacedJSONObject) throws -> GeometryPlacement {
        GeometryPlacement(
            position: try clip.member("position").optional { value in
                try values.carriedValue(value) { try values.geometryPoint($0) }
            },
            anchor: try clip.member("anchor").optional(values.geometryAnchor)
        )
    }

    // A clip with `timeRemap` has no `in`, `out` or `loop`.
    private func timing(of clip: PlacedJSONObject) throws -> MediaTiming {
        let origin = try clip.member("origin").number()
        if let timeRemap = try clip.member("timeRemap").optional(values.numbers) {
            return .remapped(origin: origin, timeRemap: timeRemap)
        }

        return .played(PlayedRange(
            map: TimeMap(origin: origin, in: try clip.member("in").number(), speed: try clip.member("speed").number()),
            out: try clip.member("out").number(),
            loop: try clip.member("loop").bool()
        ))
    }

    // A sound plays its media, with `nested` null, or a nested sequence's sounds, with `media` null.
    private func source(of sound: PlacedJSONObject) throws -> ResolvedSoundSource {
        let media = try sound.member("media")
        let nested = try sound.member("nested")
        if !media.isNull {
            guard nested.isNull else {
                throw DocumentError.invalidValue(
                    place: nested.place,
                    kind: nested.kind,
                    reason: "a sound of media plays no nested sequence, so it is null, found \(nested.value.written)"
                )
            }

            return .pinned(try values.media(media))
        }
        guard !nested.isNull else {
            throw DocumentError.invalidValue(
                place: media.place,
                kind: media.kind,
                reason: "a sound without a nested sequence plays media, found null"
            )
        }

        let object = try nested.object(kind: "nested", keys: ["audio", "audioFilter"])
        return .nested(
            try object.member("audio").elements().map(self.sound),
            audioFilter: try values.timed(object.member("audioFilter"), as: LookStructureTable.resolvedAudioFilter)
        )
    }

    private func sound(_ value: PlacedJSONValue) throws -> ResolvedSound {
        let sound = try value.object(kind: "audio", keys: [
            "place", "media", "nested", "in", "origin", "out", "speed", "loop", "start", "end", "audible", "uncovered",
            "volume", "pan", "fadeIn", "fadeOut", "incoming", "outgoing", "audioFilter"
        ])
        let range = { (key: String) in try sound.member(key).optional(values.range) }

        return ResolvedSound(
            place: try sound.member("place").string(),
            source: try source(of: sound),
            played: PlayedRange(
                map: TimeMap(
                    origin: try sound.member("origin").number(),
                    in: try sound.member("in").number(),
                    speed: try sound.member("speed").number()
                ),
                out: try sound.member("out").number(),
                loop: try sound.member("loop").bool()
            ),
            start: try sound.member("start").number(),
            end: try sound.member("end").number(),
            audible: try values.range(sound.member("audible")),
            uncovered: try sound.member("uncovered").elements().map { try values.range($0) },
            volume: try values.numbers(sound.member("volume")),
            pan: try values.numbers(sound.member("pan")),
            fadeIn: try range("fadeIn"),
            fadeOut: try range("fadeOut"),
            incoming: try sound.member("incoming").optional(crossfade),
            outgoing: try sound.member("outgoing").optional(crossfade),
            audioFilter: try values.timed(sound.member("audioFilter"), as: LookStructureTable.resolvedAudioFilter)
        )
    }

    private func crossfade(_ value: PlacedJSONValue) throws -> Crossfade {
        let crossfade = try value.object(kind: "crossfade", keys: ["start", "end", "audio"])

        return Crossfade(
            range: TimeRange(start: try crossfade.member("start").number(), end: try crossfade.member("end").number()),
            curve: try curve(crossfade.member("audio"))
        )
    }

    private func curve(_ value: PlacedJSONValue) throws -> CrossfadeCurve {
        try value.name(among: CrossfadeCurve.allCases.map(\.rawValue), CrossfadeCurve.init)
    }

    // Pinned media, or a nested sequence, told apart by their `kind`.
    private func media(_ value: PlacedJSONValue) throws -> ResolvedMediaContent {
        let kinds = ResolvedValueReader.mediaKinds + ["sequence"]
        let kind = try values.member("kind", of: value, kind: value.kind)
            .name(among: kinds) { kinds.contains($0) ? $0 : nil }
        guard kind == "sequence" else { return .pinned(try values.media(value)) }

        return .nested(try document(value))
    }

    private func trackMatte(_ value: PlacedJSONValue) throws -> TrackMatte {
        let matte = try value.object(kind: "track matte", keys: ["clip", "mode", "invert"])
        let modes = TrackMatteMode.allCases.map(\.rawValue)

        return TrackMatte(
            clip: try matte.member("clip").string(),
            mode: try matte.member("mode").name(among: modes, TrackMatteMode.init(rawValue:)),
            isInverted: try matte.member("invert").bool()
        )
    }

    // A motion's samples in time order and on distinct frames, its spans apart, a quad on every sample or on none,
    // every scale above 0 and its `time` in a span, since evaluation interpolates in a span and takes the reference
    // frame's values from it (FRAMES-19). The motion's media is a video or image sequence, whose frames give the frame
    // each media time shows.
    private func motion(_ value: PlacedJSONValue) throws -> ResolvedClipMotion {
        let motion = try value.object(kind: "motion", keys: ["media", "time", "spans"])
        let media = try values.media(motion.member("media"))
        guard let frameTimes = media.frameTimes else {
            throw refusal(at: value.place.appending(key: "media"), "a motion lies on a video or an image sequence")
        }

        let spansValue = try motion.member("spans")
        let spans = try spansValue.elements().map { span in
            let samples = try span.elements().map(sample)
            guard !samples.isEmpty else { throw refusal(at: span.place, "a span holds at least one sample") }

            for index in samples.indices.dropFirst() where samples[index].time <= samples[index - 1].time {
                throw refusal(
                    at: span.place.appending(index: index),
                    "the samples of a span are in time order, each on a frame of its own"
                )
            }

            return ClipMotionSpan(samples: samples)
        }
        guard let first = spans.first else { throw refusal(at: spansValue.place, "a motion holds at least one span") }

        for index in spans.indices.dropFirst() where spans[index].start <= spans[index - 1].end {
            throw refusal(at: spansValue.place.appending(index: index), "the spans of a motion are in time order and apart")
        }
        let hasQuads = first.samples[0].quad != nil
        for (index, span) in spans.enumerated() {
            for (sampleIndex, sample) in span.samples.enumerated() where (sample.quad != nil) != hasQuads {
                throw refusal(
                    at: spansValue.place.appending(index: index).appending(index: sampleIndex),
                    "a motion holds a quad on every sample or on none"
                )
            }
        }

        let time = try motion.member("time").number()
        guard spans.contains(where: { $0.covers(time) }) else {
            throw refusal(at: value.place.appending(key: "time"), "the reference frame lies in a span")
        }

        return ResolvedClipMotion(
            media: media,
            motion: ClipMotion(mediaTime: time, spans: spans, frameTimes: frameTimes)
        )
    }

    private func sample(_ value: PlacedJSONValue) throws -> ClipMotionSample {
        let sample = try value.object(kind: "motion sample", keys: ["time", "position", "scale", "rotation", "quad"])
        let scale = try sample.member("scale").number()
        guard scale > 0 else { throw refusal(at: value.place.appending(key: "scale"), "a scale is above 0") }

        return ClipMotionSample(
            time: try sample.member("time").number(),
            position: try values.point(sample.member("position")),
            scale: scale,
            rotation: try sample.member("rotation").number(),
            quad: try sample.optionalMember("quad").map { try values.quad($0) }
        )
    }

    private func refusal(
        at place: Place,
        _ reason: String
    ) -> DocumentError {
        .invalidValue(place: place, kind: "motion", reason: reason)
    }

    private func transition(_ value: PlacedJSONValue) throws -> ResolvedTransition {
        let transition = try value.object(
            kind: "transition",
            keys: ["start", "end", "over", "incoming", "outgoing", "cover", "matte"]
        )
        return ResolvedTransition(
            start: try transition.member("start").number(),
            end: try transition.member("end").number(),
            over: try transition.member("over").name(among: ["incoming", "outgoing"], TransitionOrder.init),
            incoming: try transition.member("incoming").optional(values.span),
            outgoing: try transition.member("outgoing").optional(values.span),
            cover: try transition.member("cover").optional(cover),
            matte: try transition.member("matte").optional(matte)
        )
    }

    // A cover by its `kind`: a solid's colour, or media with its length, then the span.
    private func cover(_ value: PlacedJSONValue) throws -> ResolvedCover {
        let kinds = ["solid", "media"]
        let kind = try values.member("kind", of: value, kind: "cover")
            .name(among: kinds) { kinds.contains($0) ? $0 : nil }
        let isSolid = kind == "solid"
        let sourceKeys = isSolid ? ["kind", "color"] : ["kind", "media", "colorSpace", "duration"]
        let cover = try value.object(kind: "cover", keys: sourceKeys + ResolvedValueReader.spanKeys)
        let source: ResolvedCoverSource = isSolid
            ? .solid(try values.color(cover.member("color")))
            : .media(try transitionMedia(cover))

        return ResolvedCover(source: source, span: try values.span(cover))
    }

    private func matte(_ value: PlacedJSONValue) throws -> ResolvedMatte {
        let matte = try value.object(
            kind: "matte",
            keys: ["media", "colorSpace", "duration", "softness", "invert", "ease"]
        )

        return ResolvedMatte(
            media: try transitionMedia(matte),
            softness: try matte.member("softness").number(),
            isInverted: try matte.member("invert").bool(),
            ease: try values.ease(matte.member("ease"))
        )
    }

    private func transitionMedia(_ object: PlacedJSONObject) throws -> ResolvedTransitionMedia {
        let media = try values.media(object.member("media"))
        let colorSpace = try object.member("colorSpace")
        let read = try colorSpace.optional { value in
            try value.name(among: VocabularyTable.colorSpaces, ColorSpace.init)
        }
        if let refused = MediaFile(picture: media).pageRefusedColorSpace(read) {
            throw pageColorSpaceError(colorSpace, refused: refused)
        }

        return ResolvedTransitionMedia(media: media, colorSpace: read, duration: try object.member("duration").number())
    }

    // How an entry's pictures are read: media of a file in its `colorSpace`, null where the file's tags apply, and by its
    // `toneMap`, true or false, null for a page, which takes none. A nested sequence's pictures are working values
    // already, so both are null there.
    private func reading(
        of entry: PlacedJSONObject,
        media: ResolvedMediaContent
    ) throws -> (colorSpace: ColorSpace?, isToneMapped: Bool?) {
        guard case let .pinned(pinned) = media else {
            try checkNoReading(of: entry)

            return (nil, nil)
        }

        let colorSpace = try entry.member("colorSpace")
        let toneMap = try entry.member("toneMap")

        let file = MediaFile(picture: pinned)
        let read = try colorSpace.optional { try $0.name(among: VocabularyTable.colorSpaces, ColorSpace.init) }
        let isToneMapped = file.page == nil ? try toneMap.bool() : try toneMap.optional { try $0.bool() }
        switch file.pageRefusal(colorSpace: read, isToneMapped: isToneMapped) {
        case .toneMap:
            throw DocumentError.invalidValue(
                place: toneMap.place,
                kind: toneMap.kind,
                reason: "a page is not HDR and takes no toneMap, so it is null here, found \(toneMap.value.written)"
            )

        case let .colorSpace(refused):
            throw pageColorSpaceError(colorSpace, refused: refused)

        case nil:
            return (read, isToneMapped)
        }
    }

    // An entry that shows no media of a file, a solid or a nested sequence, is read in no colour space and tone mapped
    // by nothing, so its `colorSpace` and `toneMap` are null.
    private func checkNoReading(of entry: PlacedJSONObject) throws {
        for key in ["colorSpace", "toneMap"] {
            let value = try entry.member(key)
            guard value.isNull else {
                throw DocumentError.invalidValue(
                    place: value.place,
                    kind: value.kind,
                    reason: "only media of a file is read in a colour space and tone mapped, so it is null here, "
                        + "found \(value.value.written)"
                )
            }
        }
    }

    // An entry's `frameBlending`: true or false where it shows a video or an image sequence, whose media is pinned with
    // its frames, and null where it shows a still, a page or a nested sequence.
    private func frameBlending(
        of entry: PlacedJSONObject,
        media: ResolvedMediaContent
    ) throws -> Bool? {
        let frameBlending = try entry.member("frameBlending")
        guard case let .pinned(pinned) = media, pinned.frameTimes != nil else {
            guard frameBlending.isNull else {
                throw DocumentError.invalidValue(
                    place: frameBlending.place,
                    kind: frameBlending.kind,
                    reason: "only a video or an image sequence blends its frames, so it is null here, "
                        + "found \(frameBlending.value.written)"
                )
            }

            return nil
        }

        return try frameBlending.bool()
    }

    // The stop of an entry that reads a page in the colour space `refused`, written at `colorSpace`: a page is not HDR,
    // so it takes only the spaces of standard dynamic range.
    private func pageColorSpaceError(
        _ colorSpace: PlacedJSONValue,
        refused: ColorSpace
    ) -> DocumentError {
        DocumentError.unknownValue(
            place: colorSpace.place,
            kind: colorSpace.kind,
            value: refused.rawValue,
            allowed: VocabularyTable.standardDynamicRangeColorSpaces
        )
    }

    private func conform(_ value: PlacedJSONValue) throws -> Conform {
        try value.name(among: ["fit", "fill"], Conform.init)
    }
}
