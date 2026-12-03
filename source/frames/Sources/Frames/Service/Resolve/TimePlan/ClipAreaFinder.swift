//
//  ClipAreaFinder.swift
//  Frames
//
//  Created by JSilver on 11/19/26.
//

// Checks the clip each clip area names in the same document: a storyline clip with media, or a connected or sequence
// media clip, title, shape or null, drawn in the space of the clip that writes the area (both with one parent or none)
// or that clip's own parent. A storyline clip has no parent, so an unparented clip and a child of it may name it. A
// clip whose box depends on itself through clip areas stops, naming the clips in the cycle; a mask is checked as an
// area is and takes no part in a cycle, since no clip's box depends on a mask's area. A storyline clip is placed in
// output pixels by the storyline, so it takes no clip area, and its box takes part in no cycle.
struct ClipAreaFinder: Sendable {
    // MARK: - Property
    // MARK: - Initializer
    init() { }

    // MARK: - Public
    // `clips` and `links` are the connected and sequence clips in document order, `storyline` the storyline clips.
    func check(
        storyline: [StorylineClip],
        clips: [ClipPlan],
        written: [Clip],
        links: [TrackMatteLink],
        storylineLinks: [TrackMatteLink]
    ) throws {
        for (clip, link) in zip(storyline, storylineLinks) {
            let references = references(position: clip.position, place: clip.place)
                + references(points: clip.cornerPin, key: "cornerPin", place: clip.place)
            if let reference = references.first {
                throw ResolveError.clipAreaOnStoryline(place: reference.place, kind: link.kind)
            }
        }

        let named = try written.indices.map { index in
            try references(of: written[index]).map { reference in
                try self.named(reference, by: index, clips: clips, links: links, storylineLinks: storylineLinks)
            }
        }
        for index in written.indices {
            for reference in maskReferences(of: written[index]) {
                _ = try self.named(reference, by: index, clips: clips, links: links, storylineLinks: storylineLinks)
            }
        }

        var finished: Set<Int> = []
        for index in written.indices {
            var path: [Int] = []
            guard let cycle = cycle(from: index, named: named, path: &path, finished: &finished) else { continue }

            // The cycle starts at its clip that comes first, and its place is that clip's area naming the next.
            let start = cycle.firstIndex(of: cycle.min() ?? index) ?? 0
            let ordered = Array(cycle[start...] + cycle[..<start])
            let next = ordered[1 % ordered.count]
            let place = zip(references(of: written[ordered[0]]), named[ordered[0]]).first { $0.1 == next }?.0.place
            throw ResolveError.clipAreaCycle(
                place: place ?? written[ordered[0]].place,
                kind: links[ordered[0]].kind,
                ids: ordered.map { links[$0].id ?? links[$0].place.description }
            )
        }
    }

    // The ids of the clips whose boxes a clip's geometry takes through clip areas: in its `area`, `position`, a path's
    // `points` and its `cornerPin`. A mask's are left out, since a mask places nothing.
    func named(by clip: Clip) -> [String] {
        references(of: clip).map(\.clip)
    }

    // MARK: - Private
    // The index of the connected or sequence clip a reference names, checked, nil for a storyline clip, whose box
    // depends on no clip area.
    private func named(
        _ reference: ClipAreaReference,
        by index: Int,
        clips: [ClipPlan],
        links: [TrackMatteLink],
        storylineLinks: [TrackMatteLink]
    ) throws -> Int? {
        let link = links[index]
        let parent = clips[index].parent?.id
        if let storyline = storylineLinks.first(where: { $0.id == reference.clip }) {
            if let refusal = storyline.areaRefusal {
                throw ResolveError.clipAreaKind(
                    place: reference.place,
                    kind: link.kind,
                    id: reference.clip,
                    named: refusal
                )
            }
            guard parent == nil || parent == reference.clip else {
                throw ResolveError.clipAreaAcrossSpaces(
                    place: reference.place,
                    kind: link.kind,
                    id: reference.clip,
                    parent: parent,
                    namedParent: nil
                )
            }

            return nil
        }
        guard let named = links.firstIndex(where: { $0.id == reference.clip }) else {
            throw ResolveError.unknownClipArea(
                place: reference.place,
                kind: link.kind,
                id: reference.clip,
                ids: storylineLinks.compactMap(\.id) + links.compactMap(\.id)
            )
        }
        if let refusal = links[named].areaRefusal {
            throw ResolveError.clipAreaKind(place: reference.place, kind: link.kind, id: reference.clip, named: refusal)
        }

        let namedParent = clips[named].parent?.id
        guard parent == namedParent || parent == reference.clip else {
            throw ResolveError.clipAreaAcrossSpaces(
                place: reference.place,
                kind: link.kind,
                id: reference.clip,
                parent: parent,
                namedParent: namedParent
            )
        }

        return named
    }

    // The cycle a walk from `index` comes back into, depth first; `finished` holds the clips whose every walk ends.
    private func cycle(
        from index: Int,
        named: [[Int?]],
        path: inout [Int],
        finished: inout Set<Int>
    ) -> [Int]? {
        if let repeated = path.firstIndex(of: index) {
            return Array(path[repeated...])
        }
        guard !finished.contains(index) else { return nil }

        path.append(index)
        for next in named[index].compactMap({ $0 }) {
            if let cycle = cycle(from: next, named: named, path: &path, finished: &finished) {
                return cycle
            }
        }
        path.removeLast()
        finished.insert(index)

        return nil
    }

    // Every clip area a clip writes in its `area`, `position`, a path's `points` and its `cornerPin`, statically and in
    // keyframes.
    private func references(of clip: Clip) -> [ClipAreaReference] {
        geometryReferences(of: clip) + references(position: clip.position, place: clip.place)
    }

    private func geometryReferences(of clip: Clip) -> [ClipAreaReference] {
        let area = clip.area.map { area in
            entries(area, key: "area", place: clip.place).compactMap { form, place in
                form.clip.map { ClipAreaReference(place: place, clip: $0) }
            }
        } ?? []
        let points: [ClipAreaReference] = if case let .shape(shape) = clip.content, let points = shape.points {
            points.points(in: clip.place).compactMap { form, place in
                form.clip.map { ClipAreaReference(place: place.appending(key: "area"), clip: $0) }
            }
        } else {
            []
        }

        return area + points + references(points: clip.cornerPin, key: "cornerPin", place: clip.place)
    }

    private func references(
        points: PropertyValue<[PositionForm]>?,
        key: String,
        place: Place
    ) -> [ClipAreaReference] {
        guard let points else { return [] }

        return entries(points, key: key, place: place).flatMap { forms, place in
            forms.enumerated().compactMap { index, form in
                form.clip.map { clip in
                    ClipAreaReference(place: place.appending(index: index).appending(key: "area"), clip: clip)
                }
            }
        }
    }

    private func references(
        position: PropertyValue<PositionForm>?,
        place: Place
    ) -> [ClipAreaReference] {
        guard let position else { return [] }

        return entries(position, key: "position", place: place).compactMap { form, place in
            form.clip.map { ClipAreaReference(place: place.appending(key: "area"), clip: $0) }
        }
    }

    // Every clip area a clip's masks write in an `area`, a box `position` and a path's `points`, statically and in
    // keyframes, a mask written alone placed without its index.
    private func maskReferences(of clip: Clip) -> [ClipAreaReference] {
        guard let mask = clip.mask else { return [] }

        let written = mask.written.map { [($0, clip.place.appending(key: "mask"))] } ?? []
        let keyframes = mask.keyframes.map { keyframe in
            let place = clip.place.appending(key: "keyframes").appending(index: keyframe.index)
            return (keyframe.value, place.appending(key: "mask"))
        }
        return (written + keyframes).flatMap { value, place in
            if value.objectValue != nil {
                return maskReferences(in: value, place: place)
            }

            return (value.arrayValue ?? []).enumerated().flatMap { index, mask in
                maskReferences(in: mask, place: place.appending(index: index))
            }
        }
    }

    private func maskReferences(
        in mask: JSONValue,
        place: Place
    ) -> [ClipAreaReference] {
        guard let object = mask.objectValue else { return [] }

        let area = object["area"].flatMap(AreaForm.init(value:))?.clip.map {
            ClipAreaReference(place: place.appending(key: "area"), clip: $0)
        }
        let position = object["position"].flatMap(PositionForm.init(value:))?.clip.map {
            ClipAreaReference(place: place.appending(key: "position").appending(key: "area"), clip: $0)
        }
        let points = (object["points"]?.arrayValue ?? []).enumerated().compactMap { index, vertex in
            let vertexPlace = place.appending(key: "points").appending(index: index)
            let pointPlace = PathKeyTable.place(ofPointOf: vertex, at: vertexPlace)

            return PathKeyTable.point(of: vertex).flatMap(PositionForm.init(value:))?.clip.map {
                ClipAreaReference(place: pointPlace.appending(key: "area"), clip: $0)
            }
        }

        return [area, position].compactMap { $0 } + points
    }

    // A property's static value or each keyframe's, with the place that writes it.
    private func entries<Value>(
        _ property: PropertyValue<Value>,
        key: String,
        place: Place
    ) -> [(Value, Place)] {
        switch property {
        case let .value(value):
            [(value, place.appending(key: key))]

        case let .keyframes(keyframes):
            keyframes.keyframes.map { keyframe in
                (keyframe.value, place.appending(key: "keyframes").appending(index: keyframe.index).appending(key: key))
            }
        }
    }
}
