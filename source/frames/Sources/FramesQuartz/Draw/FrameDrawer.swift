//
//  FrameDrawer.swift
//  FramesQuartz
//
//  Created by JSilver on 11/17/26.
//

import CoreGraphics
import CoreImage
import Frames

// Draws the display lists of one output frame, items bottom first. An item's masks and track matte multiply its alpha
// in output pixels, and an item with a shadow casts it from that masked picture, so they do not cut the shadow. Opacity
// below 1 and the blend mode apply to the item and its shadow as a whole. A nested list, a track matte's source among
// them, is drawn on a raster at the scale it is shown at, once per frame or sample for each raster, so it is as sharp
// as its items drawn in place; every length in pixels inside it is scaled with it. A picture with a corner pin is
// warped onto it from a raster of its whole list. A page of a PDF is read from the decoder at the scale its raster
// shows it at, so it is as sharp as its paths drawn there. A media source with a frame blend shows the mixed picture of
// its two frames (`FrameMixer`), which its item draws as it draws a frame. Each list is drawn in the form of the
// working values its `compositing` names, which its items are composited, covered, resampled, blurred and mixed in, and
// its picture is converted to the form of the list that shows it. A frame given as sample lists is the mean of their
// pictures, each drawn as a frame of its items with the list's size, background and compositing, and the nested rasters
// of one sample are released before the next is drawn. The frame is a half float bitmap of encoded working values.
final class FrameDrawer {
    // MARK: - Property
    let chain: FilterChain

    private let pictures: MediaPictureCache
    private let glyphDrawer: GlyphDrawer

    // A page's whole picture is read where it holds at most this many pixels, a 4096 by 4096 square.
    private static let wholePagePixels = 1 << 24
    // How far past a pixel, in the raster's pixels, a transition matte's resampling reads its picture.
    private static let matteResamplingReach: CGFloat = 3
    // The largest grid position of a page part, 2^53, below which a double holds every whole number, so the region's
    // corners and the transform the decoder draws it with are exact.
    private static let largestGridPosition: CGFloat = 0x1p53

    private var nested: [(list: DisplayList, raster: Raster, image: CGImage)] = []
    private var mixedPictures: [(picture: MixedPicture, compositing: Compositing, image: SourceImage)] = []

    // MARK: - Initializer
    init(
        pictures: MediaPictureCache,
        tables: LookUpTableCache,
        fonts: FontLibrary
    ) {
        self.pictures = pictures
        self.chain = FilterChain(tables: tables, pictures: pictures)
        self.glyphDrawer = GlyphDrawer(fonts: fonts)
    }

    // MARK: - Public
    func draw(_ list: DisplayList) throws -> FrameContext {
        try draw(list, on: Raster(holding: list.size))
    }

    // The item of `list`, written in a list of `seed`, drawn alone on a transparent layer of `area`, whole pixels of
    // `raster`, which the list is drawn on and its blend mode then lays over `backdrop`, what is drawn below it, an
    // image of the raster's bounds that an adjustment reads. The layer's pixel (0, 0) is the raster's pixel at the
    // area's top left.
    func layer(
        of item: DisplayItem,
        in list: DisplayList,
        seed: Int,
        area: CGRect,
        on raster: Raster,
        over backdrop: () throws -> CIImage
    ) throws -> FrameContext {
        let layer = try FrameContext(width: Int(area.width), height: Int(area.height), compositing: list.compositing)
        layer.context.translateBy(x: -area.minX, y: -area.minY)
        let drawing = try drawing(of: item, compositing: list.compositing, over: backdrop, on: raster, seed: seed)
        try draw(item, of: list, drawing: drawing, on: raster, within: area, in: layer)

        return layer
    }

    // The whole pixels of `raster`, which the list is drawn on, that the item's layer covers: its drawn box carried
    // onto the raster and moved out to whole pixels and one more, within the raster, and the whole raster for an item
    // that casts a shadow, adjusts what is below it, carries a picture onto a corner pin or whose box its transform
    // flattens.
    func area(
        of item: DisplayItem,
        in list: DisplayList,
        on raster: Raster
    ) -> CGRect {
        if shadow(of: item.content) != nil { return raster.bounds }
        if case .adjust = item.content { return raster.bounds }
        if case let .picture(picture) = item.content, picture.cornerPin != nil { return raster.bounds }
        guard let drawn = drawnBounds(of: item, in: list) else { return raster.bounds }

        let carried = drawn.applying(matrix(of: item, on: raster))
        guard [carried.minX, carried.minY, carried.maxX, carried.maxY].allSatisfy(\.isFinite) else {
            return raster.bounds
        }

        let left = carried.minX.rounded(.down) - 1
        let top = carried.minY.rounded(.down) - 1
        let right = carried.maxX.rounded(.up) + 1
        let bottom = carried.maxY.rounded(.up) + 1

        return CGRect(x: left, y: top, width: right - left, height: bottom - top).intersection(raster.bounds)
    }

    // What the item's masks and track matte multiply its alpha by over `region`, whole pixels of the raster, rows from
    // the top: the masks' result times the track matte's value, multiplied in floating point and held as eight bits, nil
    // where the item has neither.
    func coverage(
        of item: DisplayItem,
        over region: CGRect,
        on raster: Raster
    ) throws -> CGImage? {
        let masks = item.mask.isEmpty
            ? nil
            : try MaskDrawer().values(of: item.mask, over: region, on: raster.transform)
        let matte = try item.trackMatte.map { trackMatte in
            try TrackMatteDrawer().values(
                of: trackMatte,
                source: try image(of: trackMatte.source, on: raster),
                over: region
            )
        }
        let factors = [masks, matte].compactMap { $0 }
        guard let first = factors.first else { return nil }

        let values = factors.dropFirst().reduce(first) { product, values in zip(product, values).map(*) }

        return try CGImage.coverage(of: values, width: Int(region.width), height: Int(region.height))
    }

    // `backdrop`, an image of the raster's bounds, through the adjustment's filter, left unrendered. The filter's
    // lengths are in the list's output pixels, scaled onto the raster.
    func filtered(
        _ backdrop: CIImage,
        by adjust: AdjustItem,
        on raster: Raster,
        seed: Int,
        compositing: Compositing
    ) throws -> CIImage {
        // Core Image counts rows from the bottom.
        let listFrame = CGRect(
            x: raster.frame.minX,
            y: CGFloat(raster.height) - raster.frame.maxY,
            width: raster.frame.width,
            height: raster.frame.height
        )

        return try chain
            .apply(
                adjust.filter,
                to: backdrop,
                seed: seed,
                scale: raster.transform.lengthScale,
                frame: listFrame,
                compositing: compositing
            )
            .cropped(to: backdrop.extent)
    }

    // The nested list an item shows whole over the whole of `list`, with nothing of its own between the two: drawing
    // that list's items straight onto the frame gives what drawing it apart and laying it over the frame would. Its
    // items draw over one another alone, since a blend mode or an adjustment would take the frame for its backdrop.
    func listDrawnInPlace(
        by item: DisplayItem,
        of list: DisplayList
    ) -> DisplayList? {
        guard
            case let .picture(picture) = item.content,
            case let .displayList(inner) = picture.source,
            case let .items(innerItems) = inner.content
        else {
            return nil
        }

        let whole = Rectangle(x: 0, y: 0, width: list.size.width, height: list.size.height)
        guard
            item.transform == .identity, item.opacity == 1, item.blend == BlendMode.normal.rawValue,
            item.mask.isEmpty, item.trackMatte == nil, item.reveal == nil,
            picture.rectangle ?? whole == whole, picture.destination == whole, picture.filter.isEmpty,
            picture.matte == nil, picture.radius == 0, picture.border == nil, picture.shadow == nil,
            picture.cornerPin == nil,
            inner.size == list.size, inner.background.alpha == 0, inner.compositing == list.compositing,
            inner.colorSpace == nil, inner.peak == nil
        else {
            return nil
        }

        let drawsAlone = innerItems.allSatisfy { inner in
            if case .adjust = inner.content { return false }

            return inner.blend == BlendMode.normal.rawValue
        }

        return drawsAlone ? inner : nil
    }

    // Whether the item's masks and track matte clip what it draws once, as one group: at an opacity below 1 with no
    // shadow, where the item is drawn into a transparency layer under their clip. Elsewhere they clip each thing it
    // draws, or the layer its shadow is cast from.
    func clipsAsOneGroup(_ item: DisplayItem) -> Bool {
        item.opacity < 1 && shadow(of: item.content) == nil
    }

    func shadow(of content: DisplayContent) -> DropShadow? {
        switch content {
        case let .picture(picture):
            picture.shadow

        case let .path(path):
            path.shadow

        case .glyphs, .adjust:
            nil
        }
    }

    // The rectangle the item's reveal cuts it to in its own coordinates, nil where it has none or where the rectangle
    // holds everything the item draws, which a hard straight edge leaves whole. A clip's smoothed edge would scale the
    // pixels the item's own edge crosses, so a reveal that holds the item is not drawn.
    func cut(
        of item: DisplayItem,
        in list: DisplayList
    ) -> CGRect? {
        guard let reveal = item.reveal else { return nil }

        let cut = CGRect(reveal)
        guard let drawn = drawnBounds(of: item, in: list), cut.contains(drawn) else { return cut }

        return nil
    }

    // A page picture is read in the part of the picture's region the raster shows, grown by how far what is drawn
    // reads past it.
    func pageImage(
        of frame: MediaFrame,
        in picture: PictureItem,
        shownBy matrix: CGAffineTransform,
        on raster: Raster
    ) throws -> SourceImage? {
        let size = try pictures.pageSize(of: frame)
        guard let placement = picture.placement(ofSourceSized: CGSize(width: size.width, height: size.height)) else {
            return nil
        }

        return try pageImage(
            of: frame,
            sized: size,
            within: picture.rectangle.map(CGRect.init),
            shownBy: placement.concatenating(matrix),
            reaching: reach(of: picture, through: matrix, rasterScale: raster.transform.lengthScale),
            on: raster
        )
    }

    // A transition matte's picture, stretched over the destination. A page is read by the rule of a page picture at
    // the scale the whole map shows it at, its stretch over the destination and then `matrix`, in the part the raster
    // shows grown by how far the picture and the matte's resampling read past it. It is nil where none of it is shown.
    func image(
        of matte: PictureMatte,
        in picture: PictureItem,
        shownBy matrix: CGAffineTransform,
        on raster: Raster
    ) throws -> SourceImage? {
        guard matte.frame.picture == .page else { return try pictures.source(of: matte.frame) }

        let size = try pictures.pageSize(of: matte.frame)
        let destination = picture.destination
        let stretch = CGAffineTransform(
            a: destination.width / size.width,
            b: 0,
            c: 0,
            d: destination.height / size.height,
            tx: destination.x,
            ty: destination.y
        )
        let margin = reach(of: picture, through: matrix, rasterScale: raster.transform.lengthScale)

        return try pageImage(
            of: matte.frame,
            sized: size,
            within: nil,
            shownBy: stretch.concatenating(matrix),
            reaching: margin + Self.matteResamplingReach,
            on: raster
        )
    }

    // How far past the raster, in its pixels, the picture's filter and shadow read its source, and the items of a list
    // it shows read past what is drawn of the list.
    func reach(
        of picture: PictureItem,
        through matrix: CGAffineTransform,
        rasterScale: CGFloat
    ) -> CGFloat {
        let scale = matrix.axisScale
        let filter = chain.reach(of: picture.filter) * max(scale.width, scale.height)
        let shadow = picture.shadow.map { CGFloat(CastShadow($0, through: matrix, rasterScale: rasterScale).margin) } ?? 0
        var items = 0.0
        if
            case let .displayList(list) = picture.source,
            let placement = picture.placement(ofSourceSized: CGSize(width: list.size.width, height: list.size.height))
        {
            let shown = placement.concatenating(matrix).axisScale
            items = reach(of: list) * max(shown.width, shown.height)
        }

        return (filter + shadow + items).rounded(.up)
    }

    // How far past the edge of its raster, in its output pixels, a list's items read what is drawn on that raster. An
    // adjustment reads the backdrop the adjustments below it filtered, so their reaches add up. A track matte's source
    // is drawn on the same raster and read as far out as the item casts its shadow from. A nested list's own raster is
    // grown past this raster by its picture's reach, so it adds nothing here.
    func reach(of list: DisplayList) -> CGFloat {
        switch list.content {
        case let .items(items):
            return reach(of: items)

        case let .samples(samples):
            return samples.map(reach(of:)).max() ?? 0
        }
    }

    // MARK: - Private
    // Sample lists that are all equal draw one picture, which is their mean.
    private func draw(
        _ list: DisplayList,
        on raster: Raster
    ) throws -> FrameContext {
        switch list.content {
        case let .items(items):
            return try draw(items, of: list, place: "items", on: raster)

        case let .samples(samples):
            guard let first = samples.first, samples.contains(where: { $0 != first }) else {
                return try draw(samples.first ?? [], of: list, place: "samples[0]", on: raster)
            }

            let sum = AccumulationBuffer(width: raster.width, height: raster.height)
            for (index, sample) in samples.enumerated() {
                sum.add(try draw(sample, of: list, place: "samples[\(index)]", on: raster))
                nested.removeAll()
            }

            return try sum.mean(compositing: list.compositing)
        }
    }

    // `items` are the list's own or one of its sample lists, and `place` is their path in the list.
    private func draw(
        _ items: [DisplayItem],
        of list: DisplayList,
        place: String,
        on raster: Raster
    ) throws -> FrameContext {
        let frame = try FrameContext(width: raster.width, height: raster.height, compositing: list.compositing)
        frame.context.setFillColor(list.background.cgColor)
        frame.context.fill(frame.bounds)
        try draw(items, seed: list.seed, of: list, place: place, on: raster, in: frame)

        return frame
    }

    // `seed` is that of the list the items were written in, which for the items of a list drawn in place is not `list`.
    private func draw(
        _ items: [DisplayItem],
        seed: Int,
        of list: DisplayList,
        place: String,
        on raster: Raster,
        in frame: FrameContext
    ) throws {
        for (index, item) in items.enumerated() {
            guard let mode = BlendMode(rawValue: item.blend) else {
                throw QuartzError.unsupportedBlend(name: item.blend, place: "\(place)[\(index)].blend")
            }
            guard item.opacity > 0 else { continue }

            if let inner = listDrawnInPlace(by: item, of: list), case let .items(innerItems) = inner.content {
                try draw(innerItems, seed: inner.seed, of: list, place: "items", on: raster, in: frame)
                continue
            }

            if mode == .normal {
                let drawing = try self.drawing(
                    of: item,
                    compositing: list.compositing,
                    over: { try frame.ciImage() },
                    on: raster,
                    seed: seed
                )
                try draw(item, of: list, drawing: drawing, on: raster, within: raster.bounds, in: frame)
            } else {
                let layer = try layer(
                    of: item,
                    in: list,
                    seed: seed,
                    area: raster.bounds,
                    on: raster,
                    over: { try frame.ciImage() }
                )
                let blended = try Blender()
                    .composite(layer.ciImage(), over: frame.ciImage(), mode: mode, compositing: list.compositing)
                try frame.replace(with: blended)
            }
        }
    }

    private func draw(
        _ item: DisplayItem,
        of list: DisplayList,
        drawing: (CGContext) throws -> Void,
        on raster: Raster,
        within area: CGRect,
        in frame: FrameContext
    ) throws {
        let context = frame.context
        context.saveGState()
        defer { context.restoreGState() }

        // An item with a shadow is masked in the layer it casts the shadow from, and is drawn within the whole raster.
        let shadow = shadow(of: item.content)
        if shadow == nil {
            try mask(context, by: item, over: area, at: area, on: raster)
        }

        guard item.opacity < 1 else {
            try paint(item, of: list, drawing: drawing, casting: shadow, on: raster, in: frame)
            return
        }

        context.setAlpha(item.opacity)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        defer { context.endTransparencyLayer() }
        try paint(item, of: list, drawing: drawing, casting: shadow, on: raster, in: frame)
    }

    // Multiplies the alpha of what the context draws after it by the item's coverage over `region` of the raster's
    // pixels, which lies at `bounds` of the context's coordinates, so the context clips once.
    private func mask(
        _ context: CGContext,
        by item: DisplayItem,
        over region: CGRect,
        at bounds: CGRect,
        on raster: Raster
    ) throws {
        guard let image = try coverage(of: item, over: region, on: raster) else { return }

        context.clipUpright(to: bounds, mask: image)
    }

    // The item carried by its transform onto the raster and cut to its reveal, over its shadow when it casts one.
    private func paint(
        _ item: DisplayItem,
        of list: DisplayList,
        drawing: (CGContext) throws -> Void,
        casting shadow: DropShadow?,
        on raster: Raster,
        in frame: FrameContext
    ) throws {
        let context = frame.context
        let matrix = matrix(of: item, on: raster)
        guard let shadow else {
            context.concatenate(matrix)
            if let reveal = cut(of: item, in: list) { context.clip(to: reveal) }
            try drawing(context)
            return
        }

        let cast = CastShadow(shadow, through: matrix, rasterScale: raster.transform.lengthScale)
        try paint(item, of: list, drawing: drawing, castingFromLayer: cast, on: raster, in: frame)
    }

    // The item drawn on the raster and masked into a layer a margin wider than the raster on every side, so a shadow
    // cast into the raster from outside it is kept. `frame` covers the whole raster. The layer's alpha in the shadow's colour, blurred and moved, is
    // drawn below the layer, both in the frame's form.
    private func paint(
        _ item: DisplayItem,
        of list: DisplayList,
        drawing: (CGContext) throws -> Void,
        castingFromLayer shadow: CastShadow,
        on raster: Raster,
        in frame: FrameContext
    ) throws {
        let context = frame.context
        let compositing = frame.compositing
        let margin = shadow.margin
        let layer = try FrameContext(
            width: context.width + 2 * margin,
            height: context.height + 2 * margin,
            compositing: compositing
        )
        let region = CGRect(x: 0, y: 0, width: layer.width, height: layer.height)
            .offsetBy(dx: CGFloat(-margin), dy: CGFloat(-margin))
        try mask(layer.context, by: item, over: region, at: layer.bounds, on: raster)
        layer.context.translateBy(x: CGFloat(margin), y: CGFloat(margin))
        layer.context.concatenate(matrix(of: item, on: raster))
        if let reveal = cut(of: item, in: list) { layer.context.clip(to: reveal) }
        try drawing(layer.context)

        let picture = try layer.ciImage()
        var tinted = CIImage(color: CIColor(cgColor: shadow.color.cgColor))
            .cropped(to: picture.extent)
            .applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: picture])
        if shadow.blur > 0 {
            tinted = tinted.applyingGaussianBlur(sigma: shadow.blur)
        }
        // Core Image counts rows from the bottom, so a shadow moved down moves to a smaller y.
        let moved = tinted.transformed(by: CGAffineTransform(translationX: shadow.offset.width, y: -shadow.offset.height))
        let shown = CGRect(x: margin, y: margin, width: context.width, height: context.height)
        let bounds = CGRect(x: 0, y: 0, width: context.width, height: context.height)

        context.drawUpright(try FrameContext.cgImage(of: moved, in: shown, compositing: compositing), in: bounds)
        context.drawUpright(try FrameContext.cgImage(of: picture, in: shown, compositing: compositing), in: bounds)
    }

    // The box of what the item draws in its own coordinates: a picture's `dest` with its border, the box of a path's or
    // glyphs' outlines and strokes, and for an adjustment the list's frame carried back to them and cut to what its
    // masks let through, nil where its transform flattens the plane.
    private func drawnBounds(
        of item: DisplayItem,
        in list: DisplayList
    ) -> CGRect? {
        switch item.content {
        case let .picture(picture):
            return CGRect(picture.drawnBounds(carriedBy: item.transform))

        case let .path(path):
            return CGRect(path.drawnBounds(carriedBy: item.transform))

        case let .glyphs(glyphs):
            return CGRect(glyphs.drawnBounds(carriedBy: item.transform))

        case let .adjust(adjust):
            let frame = Rectangle(x: 0, y: 0, width: list.size.width, height: list.size.height)
            return adjust.drawnBounds(carriedBy: item.transform, masks: item.mask, over: frame).map { CGRect($0) }
        }
    }

    // The item's own coordinates into the raster's pixels.
    private func matrix(
        of item: DisplayItem,
        on raster: Raster
    ) -> CGAffineTransform {
        CGAffineTransform(item.transform).concatenating(raster.transform)
    }

    // What the item draws in its own coordinates, in the form `compositing` names, over `backdrop`, an image of the
    // raster's bounds. Pictures are read and an adjustment's backdrop filtered before it, since a blend mode draws it
    // into a layer of its own.
    private func drawing(
        of item: DisplayItem,
        compositing: Compositing,
        over backdrop: () throws -> CIImage,
        on raster: Raster,
        seed: Int
    ) throws -> (CGContext) throws -> Void {
        switch item.content {
        case let .picture(picture):
            if let cornerPin = picture.cornerPin {
                return try carried(picture, onto: cornerPin, transform: item.transform, compositing: compositing, on: raster)
            }

            let matrix = matrix(of: item, on: raster)
            let source = try image(of: picture, shownBy: matrix, compositing: compositing, on: raster)
            let matte = try picture.matte.flatMap { try image(of: $0, in: picture, shownBy: matrix, on: raster) }
            if picture.matte != nil, matte == nil { return { _ in } }

            return { [chain] context in
                try PictureDrawer(chain: chain).draw(
                    picture,
                    source: source,
                    matte: matte,
                    seed: seed,
                    carriedBy: item.transform,
                    compositing: compositing,
                    in: context
                )
            }

        case let .path(path):
            return { context in PathDrawer().draw(path, carriedBy: item.transform, in: context) }

        case let .glyphs(glyphs):
            return { [glyphDrawer] context in try glyphDrawer.draw(glyphs, carriedBy: item.transform, in: context) }

        case let .adjust(adjust):
            return try adjusted(
                adjust,
                transform: item.transform,
                compositing: compositing,
                over: backdrop,
                on: raster,
                seed: seed
            )
        }
    }

    // A mixed picture is computed in the form `compositing` names, the form of the list the picture is drawn in. A
    // nested list is drawn on the part of the raster its picture lands in and on the part of the list its region
    // shows, each grown by how far what is drawn reads past it, and is nil when none of it lands there.
    private func image(
        of picture: PictureItem,
        shownBy matrix: CGAffineTransform,
        compositing: Compositing,
        on raster: Raster
    ) throws -> SourceImage? {
        switch picture.source {
        case let .media(.frame(frame)):
            guard frame.picture == .page else { return try pictures.source(of: frame) }

            return try pageImage(of: frame, in: picture, shownBy: matrix, on: raster)

        case let .media(.mixed(mixed)):
            return try image(of: mixed, compositing: compositing)

        case let .displayList(list):
            let size = CGSize(width: list.size.width, height: list.size.height)
            guard let placement = picture.placement(ofSourceSized: size) else { return nil }

            let margin = reach(of: picture, through: matrix, rasterScale: raster.transform.lengthScale)
            let region = picture.rectangle.map(CGRect.init) ?? CGRect(origin: .zero, size: size)
            let listMargin = reach(of: list)
            guard
                let nested = Raster(
                    showing: list.size,
                    region: region.insetBy(dx: -listMargin, dy: -listMargin),
                    through: placement.concatenating(matrix),
                    within: raster.bounds.insetBy(dx: -margin, dy: -margin)
                )
            else {
                return nil
            }

            return SourceImage(try image(of: list, on: nested), of: list.size, drawnOn: nested)
        }
    }

    // The mixed picture of the two frames in the form `compositing` names, computed from the pictures the decoder gave,
    // frame i read before frame i + 1, the first time the frame being drawn shows it in that form and kept until the
    // frame is drawn, so every sample list of the frame shows the one picture computed once (FRAMES-31 The picture).
    private func image(
        of mixed: MixedPicture,
        compositing: Compositing
    ) throws -> SourceImage {
        if let kept = mixedPictures.first(where: { $0.picture == mixed && $0.compositing == compositing }) {
            return kept.image
        }

        let frame = try pictures.source(of: mixed.frame)
        let next = try pictures.source(of: mixed.next)
        let image = try FrameMixer().renderedMix(frame, with: next, by: mixed.blend.weight, compositing: compositing)
        mixedPictures.append((mixed, compositing, image))

        return image
    }

    // A page is drawn from one picture the decoder gives at a scale its frame alone decides (FRAMES-20 Pictures), each
    // sample list of a frame by its own items, so samples that agree on region and scale read one picture: the longer
    // axis stretch of `map`, from the page's media pixels to the raster's pixels, rounded up to a power of two.
    // The picture is the whole page where the decoder holds it at that scale in at most `wholePagePixels`, so a pan at
    // one scale reads one picture. Otherwise it is the part of `region`, the whole page where it is nil, that lands on
    // the raster grown by `margin` of its pixels, at that scale or at the largest scale at which the decoder holds that
    // part and the page's grid positions are below `largestGridPosition`. What of the picture lies outside the region
    // is cut off by the destination's outline before a filter reads it. It is nil where `map` is degenerate or holds a
    // number that is not finite, or none of the region lands there.
    private func pageImage(
        of frame: MediaFrame,
        sized size: Size,
        within region: CGRect?,
        shownBy map: CGAffineTransform,
        reaching margin: CGFloat,
        on raster: Raster
    ) throws -> SourceImage? {
        guard
            [map.a, map.b, map.c, map.d, map.tx, map.ty].allSatisfy(\.isFinite),
            map.a * map.d - map.b * map.c != 0
        else {
            return nil
        }

        let pageSize = CGSize(width: size.width, height: size.height)
        let stretch = map.axisScale
        let scale = pow(2, log2(max(stretch.width, stretch.height)).rounded(.up))
        if
            let whole = PageRegion(wholePageOf: size, scale: scale, largest: pictures.largestPictureSide),
            whole.width * whole.height <= Self.wholePagePixels
        {
            let image = try pictures.image(of: frame, region: whole, scale: scale)
            return SourceImage(image, of: pageSize, transform: CGAffineTransform(scaleX: scale, y: scale))
        }

        let page = CGRect(origin: .zero, size: pageSize)
        let visible = raster.bounds.insetBy(dx: -margin, dy: -margin)
            .applying(map.inverted())
            .intersection(region?.intersection(page) ?? page)
        guard
            !visible.isNull,
            !visible.isEmpty,
            [visible.minX, visible.minY, visible.maxX, visible.maxY].allSatisfy(\.isFinite)
        else {
            return nil
        }

        let largest = CGFloat(pictures.largestPictureSide)
        let held = min(
            PageRegion.heldScale(
                of: Size(width: visible.width, height: visible.height),
                atMost: scale,
                largest: pictures.largestPictureSide
            ),
            Self.largestGridPosition / max(pageSize.width, pageSize.height)
        )
        let left = (visible.minX * held).rounded(.down)
        let top = (visible.minY * held).rounded(.down)
        let part = PageRegion(
            x: Int(left),
            y: Int(top),
            width: Int(min(largest, max(1, (visible.maxX * held).rounded(.up) - left))),
            height: Int(min(largest, max(1, (visible.maxY * held).rounded(.up) - top)))
        )
        let image = try pictures.image(of: frame, region: part, scale: held)

        return SourceImage(
            image,
            of: pageSize,
            transform: CGAffineTransform(a: held, b: 0, c: 0, d: held, tx: -left, ty: -top)
        )
    }

    private func image(
        of list: DisplayList,
        on raster: Raster
    ) throws -> CGImage {
        if let drawn = nested.first(where: { $0.list == list && $0.raster == raster }) { return drawn.image }

        let image = try draw(list, on: raster).image()
        nested.append((list, raster, image))

        return image
    }

    private func reach(of items: [DisplayItem]) -> CGFloat {
        var adjustments = 0.0
        var mattes = 0.0
        for item in items {
            if case let .adjust(adjust) = item.content {
                adjustments += chain.reach(of: adjust.filter)
            }
            if let trackMatte = item.trackMatte {
                let shadow = shadow(of: item.content)
                    .map { shadow in
                        CGFloat(CastShadow(shadow, through: CGAffineTransform(item.transform), rasterScale: 1).margin)
                    } ?? 0
                mattes = max(mattes, reach(of: trackMatte.source) + shadow)
            }
        }

        return adjustments + mattes
    }

    // A picture carried onto its corner pin by W = H(`dest` → `cornerPin`) and then by its item's transform onto the
    // raster (FRAMES-20 Pictures). Its whole list is drawn at the scale its raster takes from that map, warped onto the
    // raster in the frame's form, and drawn back in the raster's pixels, which the item's matrix is undone for. The
    // checker lets through only a clip's group, a picture of a nested list with no filter, matte, radius, border or shadow.
    private func carried(
        _ picture: PictureItem,
        onto cornerPin: Quad,
        transform: Frames.AffineTransform,
        compositing: Compositing,
        on raster: Raster
    ) throws -> (CGContext) throws -> Void {
        let matrix = CGAffineTransform(transform).concatenating(raster.transform)
        guard
            case let .displayList(list) = picture.source,
            matrix.a * matrix.d - matrix.b * matrix.c != 0,
            let placement = picture.placement(ofSourceSized: CGSize(width: list.size.width, height: list.size.height)),
            let cornerPinMap = Homography(from: Quad(picture.destination), to: cornerPin)
        else {
            return { _ in }
        }

        let map = Homography(placement).concatenating(cornerPinMap).concatenating(Homography(matrix))
        guard
            let nested = Raster(
                showing: list.size,
                through: map,
                within: raster.bounds,
                reading: reach(of: list),
                holdingPixels: list.holdsPixels
            )
        else {
            return { _ in }
        }

        let source = CIImage(cgImage: try image(of: list, on: nested))
        let warped = try CornerPinWarper()
            .warp(source, through: Homography(nested.transform.inverted()).concatenating(map), onto: raster.bounds)
        guard !warped.extent.isEmpty else { return { _ in } }

        let image = try FrameContext.cgImage(of: warped, in: raster.bounds, compositing: compositing)

        return { context in
            context.concatenate(matrix.inverted())
            context.drawUpright(image, in: raster.bounds)
        }
    }

    // The whole backdrop through the adjustment's filter, drawn back over the frame in the raster's pixels, which the
    // item's matrix, carrying only its reveal, is undone for.
    private func adjusted(
        _ adjust: AdjustItem,
        transform: Frames.AffineTransform,
        compositing: Compositing,
        over backdrop: () throws -> CIImage,
        on raster: Raster,
        seed: Int
    ) throws -> (CGContext) throws -> Void {
        let matrix = CGAffineTransform(transform).concatenating(raster.transform)
        guard matrix.a * matrix.d - matrix.b * matrix.c != 0 else { return { _ in } }

        let backdrop = try backdrop()
        let filtered = try self.filtered(backdrop, by: adjust, on: raster, seed: seed, compositing: compositing)
        let image = try FrameContext.cgImage(of: filtered, in: backdrop.extent, compositing: compositing)

        return { context in
            context.concatenate(matrix.inverted())
            context.drawUpright(image, in: raster.bounds)
        }
    }
}
