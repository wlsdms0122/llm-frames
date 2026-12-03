//
//  MediaDecoder.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// Reads the pictures and sound of media files. Frames are named by index: frame i of a video or an image sequence is
// the one at `file.frameTimes[i]`. A page of a PDF, a file of kind `page`, is read by a region of its pixel grid at a
// scale (FRAMES-21 Rules), not by frame.
package protocol MediaDecoder: Sendable {
    // The largest picture the decoder holds, as the most pixels on a side. A frame or a region of a page larger than it
    // on either side is refused, naming its size.
    var largestPictureSide: Int { get }

    // Frame `index` of `file`, a video, a still or an image sequence directory, read as `reading` says: working values
    // at depth `halfFloat`, as a bitmap or a surface (FRAMES-21 Pictures), or an analysis picture at depth `eight`, a
    // bitmap. A still has the one frame 0. A video whose frames count differently from its `frameTimes` stops,
    // and so does a picture no fixed formula converts, an image with a LUT-based ICC profile or a video with a code
    // point H.273 reserves, unless `reading` names its colour space. `play` is the play the frame is read in, whose
    // reader a video's frame is read forward from (FRAMES-21 Rules).
    func picture(
        of file: MediaFile,
        atFrame index: Int,
        play: MediaPlay,
        reading: PictureReading
    ) throws -> Pixels

    // `region` of the grid of the page `file` names at `scale` pixels per media pixel, read as `reading` says, as one
    // draw: working values at depth `halfFloat`, with what the page paints nothing over and what lies off it
    // transparent, or an analysis picture at depth `eight`, the page over white (FRAMES-3 PDF pages). A working
    // reading's target peak does not apply, since a page is not HDR. A region whose width or height is under 1 or above
    // `largestPictureSide`, a scale of 0 or less, and a page the decoder refuses stop.
    func picture(
        of file: MediaFile,
        region: PageRegion,
        scale: Double,
        reading: PictureReading
    ) throws -> Pixels

    // The size in media pixels of the page `file` names, as it is displayed (FRAMES-3 PDF pages), which its pixel grid
    // covers at scale 1. A file that names no page, or a page the file does not hold, stops.
    func pageSize(of file: MediaFile) throws -> Size

    // The size in pixels of the pictures of `file`, a video, a still or an image sequence directory, as displayed: the
    // size of every picture `picture(of:atFrame:play:reading:)` gives of it. A page, a sound and a file it cannot read stop.
    func pictureSize(of file: MediaFile) throws -> Size

    // How the pictures of `file`, a video, a still, an image sequence directory or a page, are taken to working values.
    func colorReading(of file: MediaFile) throws -> ColorReading

    // Refuses, before any frame is read, a file it cannot read, a picture larger than `largestPictureSide`, a video
    // whose frames count differently from its `frameTimes`, a page it does not read (FRAMES-3 PDF pages), and,
    // where `reading` is how its pictures are to be read, a picture that reading would stop at: one no fixed formula
    // converts, with no colour space named. `reading` is nil where no picture is read, or where the caller reads it as
    // `colorReading(of:)` says.
    func check(
        _ file: MediaFile,
        reading: PictureReading?
    ) throws

    // Tells the decoder that frames `indices` of `file` are asked next in `play`, read as `reading`, in that order, by
    // a caller that has read every frame it asks before them, so the decoder reads them ahead of the asks, from the
    // play's reader, which so moves only forward. A file that is no video, and a frame its video does not have, are
    // read where they are asked (FRAMES-21 Rules).
    func readAhead(
        of file: MediaFile,
        atFrames indices: [Int],
        play: MediaPlay,
        reading: PictureReading
    )

    // How many frames after the one being rendered the decoder is told the media frames of, by
    // `expect(of:atFrames:play:)`.
    var framesAhead: Int { get }

    // Tells the decoder that frames `indices` of `file` are the frames `play` asks, in any reading, over the
    // `framesAhead` frames rendered after the one being rendered, in the order they are asked, replacing what it was
    // told of the play before. The decoder reads none of them for the telling: it is what a reader opened for the play
    // reads on to (FRAMES-21 Rules). A file that is no video is told to no effect.
    func expect(
        of file: MediaFile,
        atFrames indices: [Int],
        play: MediaPlay
    )

    // Ends the frame being rendered, which showed `frames`: the media frames the renderer read for it, in the order it
    // read them, those it drew from a picture it kept from another play's read among them. frames renders the frames of
    // a document one after another, so a play none of `frames` is in, and none of the frames told by
    // `readAhead(of:atFrames:play:reading:)` since the frame before was rendered is in, is over: the decoder closes
    // what it opened to read it, gives back to the run's budget what it holds for it and keeps no record of it, so a
    // frame asked in it later starts it as a new play does (FRAMES-21 Rules). A file read with no frame rendered is one
    // play until the command ends.
    func frameRendered(showing frames: [MediaFrame])

    // What the decoder has read since it was made, how it read each medium's pictures and its time reading
    // (FRAMES-23 Runs).
    func readings() -> MediaReadings

    // The first sound track of `file` over media time [start, end) on the file's presentation timeline, at the file's
    // sample rate and channels. A range running past the end of the sound gives the frames there are, and an empty one
    // gives none, with the rate and channels.
    func sound(
        of file: MediaFile,
        from start: Double,
        to end: Double
    ) throws -> SoundBuffer
}

extension MediaDecoder {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    // Frame `index` of `file` read on its own, as working values in the colour space its tags name, an HDR picture
    // taken as display light.
    package func picture(
        of file: MediaFile,
        atFrame index: Int
    ) throws -> Pixels {
        try picture(of: file, atFrame: index, play: .file, reading: .tagged)
    }

    // A display list's media frame, read as the frame says: a frame by its index in its play, and a page whole at the
    // scale of its analysis picture.
    package func picture(of frame: MediaFrame) throws -> Pixels {
        let file = MediaFile(picture: frame.media)
        switch frame.picture {
        case let .frame(index):
            return try picture(of: file, atFrame: index, play: frame.play, reading: frame.reading)

        case .page:
            return .bitmap(try picture(ofWholePage: file, reading: frame.reading).picture)
        }
    }

    // Tells the decoder the display list's media frames `frames` are asked next, in that order: each file's frames in
    // each play and reading, a page's picture left out, as it reads a page whole where it is asked.
    package func readAhead(of frames: [MediaFrame]) {
        var tellings: [(frame: MediaFrame, indices: [Int])] = []
        for frame in frames {
            guard case let .frame(index) = frame.picture else { continue }

            let told = tellings.firstIndex {
                $0.frame.media == frame.media && $0.frame.play == frame.play && $0.frame.reading == frame.reading
            }
            if let told {
                tellings[told].indices.append(index)
            } else {
                tellings.append((frame, [index]))
            }
        }
        for (frame, indices) in tellings {
            readAhead(
                of: MediaFile(picture: frame.media),
                atFrames: indices,
                play: frame.play,
                reading: frame.reading
            )
        }
    }

    // Tells the decoder the media frames `frames` are those the frames rendered after the one being rendered ask, in
    // that order: each file's frames in each play, a page's picture left out.
    package func expect(of frames: [MediaFrame]) {
        var tellings: [(frame: MediaFrame, indices: [Int])] = []
        for frame in frames {
            guard case let .frame(index) = frame.picture else { continue }

            if let told = tellings.firstIndex(where: { $0.frame.media == frame.media && $0.frame.play == frame.play }) {
                tellings[told].indices.append(index)
            } else {
                tellings.append((frame, [index]))
            }
        }
        for (frame, indices) in tellings {
            expect(of: MediaFile(picture: frame.media), atFrames: indices, play: frame.play)
        }
    }

    // The scale of the analysis picture of a page of `size` media pixels, the scale `extract` writes it at: 4 pixels
    // per media pixel, or the largest at which the decoder holds the whole page where that is less (FRAMES-21 Rules).
    package func analysisScale(ofPageSize size: Size) -> Double {
        PageRegion.heldScale(of: size, atMost: 4, largest: largestPictureSide)
    }

    // The region of the whole page of `size` media pixels in its analysis picture, at `analysisScale(ofPageSize:)`,
    // with that scale.
    package func analysisRegion(ofPageSize size: Size) -> (region: PageRegion, scale: Double) {
        PageRegion.wholePage(of: size, atMost: analysisScale(ofPageSize: size), largest: largestPictureSide)
    }

    // The whole page `file` names, at `analysisScale(ofPageSize:)`, read as `reading` says, with that scale.
    package func picture(
        ofWholePage file: MediaFile,
        reading: PictureReading
    ) throws -> (picture: Bitmap, scale: Double) {
        let (region, scale) = analysisRegion(ofPageSize: try pageSize(of: file))

        return (try picture(of: file, region: region, scale: scale, reading: reading).bitmap, scale)
    }

    // MARK: - Private
}
