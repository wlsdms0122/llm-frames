//
//  LayerCompositor.swift
//  FramesQuartz
//
//  Created by JSilver on 11/25/26.
//

import CoreGraphics
import CoreImage
import Frames

// Composites one frame's list on the GPU as a Core Image image of the list's raster, rows counted from the bottom, in
// the form the list's `compositing` names, every image left unrendered until the frame is rendered. Its items are laid
// bottom first, each a layer laid over what is below it by source-over or by its blend mode's kernel (`Blender`). A
// list given as sample lists is the mean of their pictures (`SampleAverager`), the items every sample list starts
// with composited once below them all and the mean summed over the part of the raster the other items cover.
//
// A picture is a layer made on the GPU. Its source is the decoder's pixels of a media frame, the mixed picture of two
// frames, which `FrameMixer` mixes in the list's form, a page as `FrameDrawer` reads it, or a nested list composited
// here on the raster `FrameDrawer` would draw it on. It is resampled by `PictureResampler` and covered as
// `PictureDrawer` covers it, or, filtered or under a transition matte, it is the image `PictureDrawer` filters it into.
// A picture with a corner pin is its nested list warped by `CornerPinWarper`. Its border is drawn by `PictureDrawer`
// into a layer of the part of the raster it covers. The picture and the border are each cut by the item's reveal and
// times the coverage of its masks and track matte, as Core Graphics clips each of the two when `FrameDrawer` draws
// them, and the two together times that coverage where the item is drawn as one group, at an opacity below 1 with no
// shadow. Its shadow is cast from the two as `FrameDrawer` casts one, and the whole is scaled by its opacity.
//
// An adjustment with no reveal is the image below it through its filter, times the coverage of its masks and track
// matte and its opacity. A path, glyphs and an adjustment with a reveal are drawn by `FrameDrawer` into a layer of the
// part of the raster the item covers. A path and glyphs are drawn at full opacity and scaled by the item's opacity
// here, and at an opacity below 1 with no shadow drawn without their masks and track matte and multiplied by that
// coverage here, as one group. What `FrameDrawer` draws of an item that reads nothing below it, the coverage of
// masks and a track matte, and a picture's rounded corners and border are kept from one frame to the next
// (`DrawnLayerCache`). The items of a nested list drawn in place are laid one by one, as `FrameDrawer` draws them.
final class LayerCompositor {
    // MARK: - Property
    private let drawer: FrameDrawer
    private let pictures: MediaPictureCache
    private let drawn: DrawnLayerCache

    // The pictures the layers read, held until the frame is rendered.
    private var read: [Pixels] = []
    // The media pictures the layers show, each kept so that every layer that shows one, in every sample list, reads the
    // same image, which Core Image reads once for the frame where a new image of the same pixels is read again.
    private var shownPictures: [(picture: SourcePicture, source: ResamplingSource)] = []
    // The nested lists composited, each on its raster and in the form of the list that shows it.
    private var nested: [(list: DisplayList, raster: Raster, compositing: Compositing, image: CIImage)] = []

    // MARK: - Initializer
    init(
        drawer: FrameDrawer,
        pictures: MediaPictureCache,
        drawn: DrawnLayerCache
    ) {
        self.drawer = drawer
        self.pictures = pictures
        self.drawn = drawn
    }

    // MARK: - Public
    // The frame of the list over its background, its extent the bounds of the list's own raster.
    func image(of list: DisplayList) throws -> CIImage {
        try image(of: list, on: Raster(holding: list.size))
    }

    // The picture item's layer on `raster`, which `list` is composited on, nil where the item is not a picture.
    // `seed` is that of the list the item was written in.
    func picture(
        of item: DisplayItem,
        in list: DisplayList,
        seed: Int,
        on raster: Raster
    ) throws -> CIImage? {
        guard case let .picture(picture) = item.content else { return nil }

        let matrix = CGAffineTransform(item.transform).concatenating(raster.transform)
        // A picture that casts a shadow is drawn as far past the raster as the shadow reaches into it from.
        let margin = picture.shadow
            .map { CGFloat(CastShadow($0, through: matrix, rasterScale: raster.transform.lengthScale).margin) } ?? 0
        let bounds = raster.bounds.insetBy(dx: -margin, dy: -margin)
        guard let parts = try parts(of: picture, carriedBy: item.transform, in: list, seed: seed, within: bounds, on: raster) else {
            return .empty()
        }

        let isGroup = drawer.clipsAsOneGroup(item)
        let extent = parts.picture.extent.union(parts.border?.extent ?? .null).intersection(bounds)
        guard !extent.isNull, !extent.isEmpty else { return .empty() }

        let reveal = try self.reveal(of: item, in: list, through: matrix, over: extent, on: raster)
        let coverage = try self.coverage(of: item, over: extent, on: raster)
        let cut = { (image: CIImage) -> CIImage in
            var image = image
            if let reveal {
                image = image.applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: reveal])
            }
            if let coverage, !isGroup {
                image = self.multiplied(image, by: coverage)
            }

            return image
        }
        var image = cut(parts.picture)
        if let border = parts.border {
            image = cut(border).composited(over: image)
        }
        if let coverage, isGroup {
            image = multiplied(image, by: coverage)
        }
        if let shadow = picture.shadow {
            image = image.composited(over: cast(shadow, from: image, through: matrix, on: raster))
        }

        return scaled(image, by: item.opacity)
    }

    // MARK: - Private
    private func image(
        of list: DisplayList,
        on raster: Raster
    ) throws -> CIImage {
        let background = CIImage(color: CIColor(cgColor: list.background.cgColor)).cropped(to: raster.bounds)
        switch list.content {
        case let .items(items):
            var frame = background
            try lay(items[...], seed: list.seed, of: list, place: "items", on: raster, over: &frame)

            return frame

        case let .samples(samples):
            // Sample lists that are all equal composite one picture, which is their mean.
            guard let first = samples.first, samples.contains(where: { $0 != first }) else {
                var frame = background
                try lay((samples.first ?? [])[...], seed: list.seed, of: list, place: "samples[0]", on: raster, over: &frame)

                return frame
            }

            let shortest = samples.map(\.count).min() ?? 0
            let shared = (0..<shortest).first { index in samples.contains { $0[index] != first[index] } } ?? shortest
            var backdrop = background
            try lay(first[..<shared], seed: list.seed, of: list, place: "samples[0]", on: raster, over: &backdrop)
            if shared > 0 {
                backdrop = backdrop.insertingIntermediate()
            }
            // A pixel no sample list draws on past the shared items is the backdrop's in every sample picture, and so
            // in their mean, which is summed over the other pixels alone.
            var drawn = CGRect.null
            let pictures = try samples.enumerated().map { index, sample in
                var frame = backdrop
                let covered = try lay(
                    sample[shared...],
                    seed: list.seed,
                    of: list,
                    place: "samples[\(index)]",
                    on: raster,
                    over: &frame
                )
                drawn = drawn.union(covered)

                return frame
            }
            let region = drawn.integral.intersection(raster.bounds)
            guard !region.isNull, !region.isEmpty else { return backdrop }

            let mean = try SampleAverager().mean(of: pictures.map { $0.cropped(to: region) }, over: region)

            return region == raster.bounds ? mean : replaced(backdrop, by: mean, over: region)
        }
    }

    // A nested list composited on `raster`, as an image in the form `compositing` names, the form of the list that
    // shows it: a list in the other form is rendered in its own and read back as an image of that form.
    private func image(
        of list: DisplayList,
        on raster: Raster,
        shownIn compositing: Compositing
    ) throws -> CIImage {
        if let kept = nested.first(where: { $0.list == list && $0.raster == raster && $0.compositing == compositing }) {
            return kept.image
        }

        var image = try image(of: list, on: raster)
        if list.compositing != compositing {
            image = CIImage(
                cgImage: try FrameContext.cgImage(
                    of: image,
                    in: raster.bounds,
                    compositing: list.compositing,
                    holdingSamples: list.holdsSamples
                )
            )
        }
        nested.append((list, raster, compositing, image))

        return image
    }

    // Lays the items over `frame` and gives the part of the raster their layers cover, outside which the frame is
    // left as it was. `seed` is that of the list the items were written in, and `place` is the path in the list of the
    // array they are a part of, whose indices they keep.
    @discardableResult
    private func lay(
        _ items: ArraySlice<DisplayItem>,
        seed: Int,
        of list: DisplayList,
        place: String,
        on raster: Raster,
        over frame: inout CIImage
    ) throws -> CGRect {
        var covered = CGRect.null
        for (index, item) in zip(items.indices, items) {
            guard let mode = BlendMode(rawValue: item.blend) else {
                throw QuartzError.unsupportedBlend(name: item.blend, place: "\(place)[\(index)].blend")
            }
            guard item.opacity > 0 else { continue }

            if let inner = drawer.listDrawnInPlace(by: item, of: list), case let .items(innerItems) = inner.content {
                covered = covered.union(
                    try lay(innerItems[...], seed: inner.seed, of: list, place: "items", on: raster, over: &frame)
                )
                continue
            }

            guard let layer = try layer(of: item, in: list, seed: seed, on: raster, over: frame) else { continue }

            frame = mode == .normal
                ? layer.composited(over: frame)
                : try Blender().composite(layer, over: frame, mode: mode, compositing: list.compositing)
            covered = covered.union(layer.extent.intersection(raster.bounds))
        }

        return covered
    }

    // The item's layer within the raster's bounds, nil where it covers none of the raster.
    private func layer(
        of item: DisplayItem,
        in list: DisplayList,
        seed: Int,
        on raster: Raster,
        over frame: CIImage
    ) throws -> CIImage? {
        if let picture = try picture(of: item, in: list, seed: seed, on: raster) {
            return picture.cropped(to: raster.bounds)
        }
        if let adjusted = try adjusted(item, in: list, seed: seed, over: frame, on: raster) { return adjusted }
        if case .adjust = item.content {
            return try drawnLayer(of: item, in: list, seed: seed, on: raster, over: frame)
        }

        // An item that reads nothing below it is drawn once for every frame and sample list that draws it alike. Its
        // opacity scales what it draws as one group, so it is drawn at full opacity and scaled here, and an item whose
        // opacity alone changes is drawn once too. At an opacity below 1 with no shadow the group is what its masks
        // and track matte clip, once, where at full opacity they clip each thing the item draws, so there the item is
        // drawn without them and the group multiplied by their coverage.
        let isGroup = drawer.clipsAsOneGroup(item)
        let opaque = isGroup ? item.opaque().uncut() : item.opaque()
        let key = DrawnLayerCache.LayerKey(item: opaque, raster: raster, compositing: list.compositing)
        guard
            var layer = try drawn.layer(for: key, drawing: {
                try drawnLayer(of: opaque, in: list, seed: seed, on: raster, over: frame)
            })
        else {
            return nil
        }

        if isGroup, let coverage = try coverage(of: item, over: layer.extent, on: raster) {
            layer = multiplied(layer, by: coverage)
        }

        return scaled(layer, by: item.opacity)
    }

    // The item drawn by `FrameDrawer` into a layer of the part of the raster it covers, as an image of the raster, nil
    // where it covers none of it.
    private func drawnLayer(
        of item: DisplayItem,
        in list: DisplayList,
        seed: Int,
        on raster: Raster,
        over frame: CIImage
    ) throws -> CIImage? {
        let area = drawer.area(of: item, in: list, on: raster)
        guard !area.isEmpty else { return nil }

        let layer = try drawer.layer(of: item, in: list, seed: seed, area: area, on: raster, over: { frame })

        return try layer.surfaceImage()
            .transformed(by: CGAffineTransform(translationX: area.minX, y: CGFloat(raster.height) - area.maxY))
    }

    // The picture and its border before the item's reveal, coverage, shadow and opacity, images of the raster within
    // `bounds`, nil where the picture draws nothing at all.
    private func parts(
        of picture: PictureItem,
        carriedBy transform: Frames.AffineTransform,
        in list: DisplayList,
        seed: Int,
        within bounds: CGRect,
        on raster: Raster
    ) throws -> (picture: CIImage, border: CIImage?)? {
        let matrix = CGAffineTransform(transform).concatenating(raster.transform)
        if let cornerPin = picture.cornerPin {
            return (try carried(picture, onto: cornerPin, through: matrix, in: list, on: raster), nil)
        }
        guard picture.destination.width > 0, picture.destination.height > 0 else { return nil }

        let source = try self.source(of: picture, shownBy: matrix, in: list, on: raster)
        var placement = CGAffineTransform.identity
        if let source {
            guard let placed = picture.placement(ofSourceSized: source.size) else { return nil }

            placement = placed
        }

        // Core Image counts the raster's rows from the bottom.
        let rasterFlip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: CGFloat(raster.height))
        let device = matrix.concatenating(rasterFlip)
        var image = CIImage.empty()
        if !picture.filter.isEmpty || picture.matte != nil {
            let matte = try picture.matte.flatMap { try drawer.image(of: $0, in: picture, shownBy: matrix, on: raster) }
            if picture.matte != nil, matte == nil { return nil }

            image = try PictureDrawer(chain: drawer.chain).filtered(
                picture,
                source: source,
                matte: matte,
                seed: seed,
                through: device,
                within: bounds,
                compositing: list.compositing
            )
        } else if let source {
            if picture.radius == 0 {
                if let shown = picture.shownSource(ofSourceSized: source.size) {
                    image = try PictureDrawer(chain: drawer.chain)
                        .resampled(source, placedBy: placement, covering: shown, through: device, within: bounds)
                }
            } else {
                let outline = PathOutline(.rect(picture.destination, radius: picture.radius)).path
                let area = outline.boundingBoxOfPath.applying(matrix).integral.intersection(bounds)
                if !area.isNull, !area.isEmpty {
                    let resampled = try PictureDrawer(chain: drawer.chain).resampled(
                        source,
                        placedBy: placement,
                        covering: picture.extendedSource(ofSourceSized: source.size),
                        through: device,
                        within: area.applying(rasterFlip)
                    )
                    let key = DrawnLayerCache.OutlineKey(
                        part: .inside,
                        destination: picture.destination,
                        radius: picture.radius,
                        transform: transform,
                        area: area,
                        raster: raster,
                        compositing: list.compositing
                    )
                    let coverage = try drawn.outline(for: key) {
                        try self.layer(over: area, of: raster, compositing: list.compositing) { context in
                            context.concatenate(matrix)
                            context.addPath(outline)
                            context.setFillColor(CGColor(gray: 1, alpha: 1))
                            context.fillPath()
                        }
                    }
                    image = resampled
                        .applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: coverage])
                }
            }
        }
        guard let border = picture.border else { return (image, nil) }

        let area = CGRect(picture.drawnBounds(carriedBy: transform)).applying(matrix)
            .integral
            .insetBy(dx: -1, dy: -1)
            .intersection(bounds)
        let key = DrawnLayerCache.OutlineKey(
            part: .border(border),
            destination: picture.destination,
            radius: picture.radius,
            transform: transform,
            area: area,
            raster: raster,
            compositing: list.compositing
        )
        let drawnBorder = try drawn.outline(for: key) {
            try layer(over: area, of: raster, compositing: list.compositing) { context in
                context.concatenate(matrix)
                PictureDrawer.border(of: picture, carriedBy: transform, in: context)
            }
        }

        return (image, drawnBorder)
    }

    // A picture's source as the GPU resamples it, nil for a nested list or a page none of which lands on the raster.
    // A nested list is composited on the part of the raster its picture lands in and on the part of the list its
    // region shows, each grown by how far what is drawn reads past it, as `FrameDrawer` draws it.
    private func source(
        of picture: PictureItem,
        shownBy matrix: CGAffineTransform,
        in list: DisplayList,
        on raster: Raster
    ) throws -> ResamplingSource? {
        switch picture.source {
        case let .media(shown):
            if case let .frame(frame) = shown, frame.picture == .page {
                return try drawer.pageImage(of: frame, in: picture, shownBy: matrix, on: raster)?.resampling
            }

            return try source(showing: shown)

        case let .displayList(inner):
            let size = CGSize(width: inner.size.width, height: inner.size.height)
            guard let placement = picture.placement(ofSourceSized: size) else { return nil }

            let margin = drawer.reach(of: picture, through: matrix, rasterScale: raster.transform.lengthScale)
            let region = picture.rectangle.map(CGRect.init) ?? CGRect(origin: .zero, size: size)
            let listMargin = drawer.reach(of: inner)
            guard
                let nested = Raster(
                    showing: inner.size,
                    region: region.insetBy(dx: -listMargin, dy: -listMargin),
                    through: placement.concatenating(matrix),
                    within: raster.bounds.insetBy(dx: -margin, dy: -margin)
                )
            else {
                return nil
            }

            let image = try image(of: inner, on: nested, shownIn: list.compositing)

            return ResamplingSource(image, of: size, transform: nested.transform)
        }
    }

    // A picture carried onto its corner pin, an image of the raster: its nested list composited on the raster
    // `FrameDrawer` draws it on and warped onto this one. It is empty where the picture shows no list or the map
    // carries none of it onto the raster.
    private func carried(
        _ picture: PictureItem,
        onto cornerPin: Quad,
        through matrix: CGAffineTransform,
        in list: DisplayList,
        on raster: Raster
    ) throws -> CIImage {
        guard
            case let .displayList(inner) = picture.source,
            matrix.a * matrix.d - matrix.b * matrix.c != 0,
            let placement = picture.placement(ofSourceSized: CGSize(width: inner.size.width, height: inner.size.height)),
            let cornerPinMap = Homography(from: Quad(picture.destination), to: cornerPin)
        else {
            return .empty()
        }

        let map = Homography(placement).concatenating(cornerPinMap).concatenating(Homography(matrix))
        guard
            let nested = Raster(
                showing: inner.size,
                through: map,
                within: raster.bounds,
                reading: drawer.reach(of: inner),
                holdingPixels: inner.holdsPixels
            )
        else {
            return .empty()
        }

        return try CornerPinWarper().warp(
            try image(of: inner, on: nested, shownIn: list.compositing),
            through: Homography(nested.transform.inverted()).concatenating(map),
            onto: raster.bounds
        )
    }

    // What the item's reveal leaves of `extent`, a rectangle of the raster's image, as the coverage Core Graphics gives
    // a clip to it, nil where the item has none or it holds everything the item draws.
    private func reveal(
        of item: DisplayItem,
        in list: DisplayList,
        through matrix: CGAffineTransform,
        over extent: CGRect,
        on raster: Raster
    ) throws -> CIImage? {
        guard let cut = drawer.cut(of: item, in: list) else { return nil }

        let area = region(of: extent, on: raster)

        return try layer(over: area, of: raster, compositing: list.compositing) { context in
            context.concatenate(matrix)
            context.clip(to: cut)
            context.concatenate(matrix.inverted())
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(area.insetBy(dx: -1, dy: -1))
        }
    }

    // The coverage of the item's masks and track matte over `extent`, a rectangle of the raster's image, as an image
    // of values there, nil where the item has neither.
    private func coverage(
        of item: DisplayItem,
        over extent: CGRect,
        on raster: Raster
    ) throws -> CIImage? {
        guard !item.mask.isEmpty || item.trackMatte != nil else { return nil }

        let area = region(of: extent, on: raster)
        let key = DrawnLayerCache.CoverageKey(mask: item.mask, trackMatte: item.trackMatte, region: area, raster: raster)

        return try drawn.coverage(for: key) {
            guard let coverage = try drawer.coverage(of: item, over: area, on: raster) else { return nil }

            // The coverage's grey values are taken as they are, outside colour management, as a clip takes them.
            return CIImage(cgImage: coverage, options: [.colorSpace: NSNull()])
                .transformed(by: CGAffineTransform(translationX: area.minX, y: CGFloat(raster.height) - area.maxY))
        }
    }

    // The whole pixels of the raster, rows from the top, that hold `extent`, a rectangle of the raster's image.
    private func region(
        of extent: CGRect,
        on raster: Raster
    ) -> CGRect {
        let whole = extent.integral

        return CGRect(x: whole.minX, y: CGFloat(raster.height) - whole.maxY, width: whole.width, height: whole.height)
    }

    // `image` with its pixels inside `region` replaced by those of `other`.
    private func replaced(
        _ image: CIImage,
        by other: CIImage,
        over region: CGRect
    ) -> CIImage {
        other.applyingFilter(
            "CIBlendWithRedMask",
            parameters: [
                kCIInputBackgroundImageKey: image,
                kCIInputMaskImageKey: CIImage(color: .white).cropped(to: region)
            ]
        )
        .cropped(to: image.extent)
    }

    // The image times the coverage's values, which are 0 outside it.
    private func multiplied(
        _ image: CIImage,
        by coverage: CIImage
    ) -> CIImage {
        image.applyingFilter(
            "CIBlendWithRedMask",
            parameters: [
                kCIInputBackgroundImageKey: CIImage(color: .clear).cropped(to: image.extent),
                kCIInputMaskImageKey: coverage
            ]
        )
    }

    // The picture a media source shows, as the GPU resamples it: the decoder's picture of a frame, or the mixed picture
    // of frame i and frame i + 1 left unrendered at the frames' size, the same image for every layer that shows it. The
    // decoder's pixels it reads are held until the frame is rendered, a mixed picture's frame i and then frame i + 1.
    private func source(showing shown: SourcePicture) throws -> ResamplingSource {
        if let kept = shownPictures.first(where: { $0.picture == shown }) { return kept.source }

        let source: ResamplingSource
        switch shown {
        case let .frame(frame):
            let (picture, pixels) = try pictures.heldSource(of: frame)
            read.append(pixels)
            source = picture.resampling

        case let .mixed(mixed):
            let (frame, pixels) = try pictures.heldSource(of: mixed.frame)
            let (next, nextPixels) = try pictures.heldSource(of: mixed.next)
            read.append(pixels)
            read.append(nextPixels)
            let picture = try FrameMixer().mixed(frame.picture, with: next.picture, by: mixed.blend.weight)
            source = ResamplingSource(picture, of: frame.size, transform: .identity)
        }
        shownPictures.append((shown, source))

        return source
    }

    // The adjustment's layer: `frame`, the image below it, through its filter, times the coverage of its masks and
    // track matte and its opacity, nil where the item is not an adjustment or has a reveal. `seed` is that of the list
    // the item was written in.
    private func adjusted(
        _ item: DisplayItem,
        in list: DisplayList,
        seed: Int,
        over frame: CIImage,
        on raster: Raster
    ) throws -> CIImage? {
        guard case let .adjust(adjust) = item.content, item.reveal == nil else { return nil }

        // The item's transform carries only its reveal, and one that flattens the plane leaves nothing drawn.
        let matrix = CGAffineTransform(item.transform).concatenating(raster.transform)
        guard matrix.a * matrix.d - matrix.b * matrix.c != 0 else { return CIImage.empty() }

        var image = try drawer.filtered(frame, by: adjust, on: raster, seed: seed, compositing: list.compositing)
        if let coverage = try coverage(of: item, over: raster.bounds, on: raster) {
            image = multiplied(image, by: coverage)
        }

        return scaled(image, by: item.opacity)
    }

    // The image times `opacity`.
    private func scaled(
        _ image: CIImage,
        by opacity: Double
    ) -> CIImage {
        guard opacity < 1 else { return image }

        let alpha = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: opacity)).cropped(to: image.extent)

        return image.applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: alpha])
    }

    // The shadow `picture` casts, an image of the raster: its alpha in the shadow's colour, blurred and moved, worked
    // out in the coordinates of the layer `FrameDrawer` casts a shadow from, a margin wider than the raster on every
    // side, so Core Image blurs it on the same grid.
    private func cast(
        _ shadow: DropShadow,
        from picture: CIImage,
        through matrix: CGAffineTransform,
        on raster: Raster
    ) -> CIImage {
        let cast = CastShadow(shadow, through: matrix, rasterScale: raster.transform.lengthScale)
        let margin = CGFloat(cast.margin)
        let layer = CGRect(origin: .zero, size: CGSize(width: raster.width, height: raster.height))
            .insetBy(dx: -margin, dy: -margin)
            .offsetBy(dx: margin, dy: margin)
        let shifted = picture.transformed(by: CGAffineTransform(translationX: margin, y: margin))
        var tinted = CIImage(color: CIColor(cgColor: cast.color.cgColor))
            .cropped(to: layer)
            .applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: shifted])
        if cast.blur > 0 {
            tinted = tinted.applyingGaussianBlur(sigma: cast.blur)
        }

        // Core Image counts rows from the bottom, so a shadow moved down moves to a smaller y.
        return tinted
            .transformed(
                by: CGAffineTransform(translationX: cast.offset.width - margin, y: -cast.offset.height - margin)
            )
            .cropped(to: raster.bounds)
    }

    // What `drawing` draws in the raster's pixels over `area`, whole pixels of the raster, as an image of the raster
    // placed at the area, drawn by Core Graphics in the form `compositing` names.
    private func layer(
        over area: CGRect,
        of raster: Raster,
        compositing: Compositing,
        drawing: (CGContext) throws -> Void
    ) throws -> CIImage {
        guard !area.isEmpty else { return CIImage.empty() }

        let layer = try FrameContext(width: Int(area.width), height: Int(area.height), compositing: compositing)
        layer.context.translateBy(x: -area.minX, y: -area.minY)
        try drawing(layer.context)

        return CIImage(cgImage: try layer.image())
            .transformed(by: CGAffineTransform(translationX: area.minX, y: CGFloat(raster.height) - area.maxY))
    }
}
