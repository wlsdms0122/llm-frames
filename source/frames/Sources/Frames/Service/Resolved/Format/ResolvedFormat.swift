//
//  ResolvedFormat.swift
//  Frames
//
//  Created by JSilver on 11/16/26.
//

// The output frame of a sequence in output pixels, its frame rate and duration (the sequence end), the colour behind
// everything, how storyline crops were conformed to it, the colour space its output is in, the mastering peak of a
// `rec2100-pq` sequence in cd/m² (nil in any other space), the form its sums of colours are taken in, and the shutter
// its frames are exposed by, which applies where the sequence is rendered as the outermost one.
struct ResolvedFormat: Equatable, Sendable {
    // MARK: - Property
    let size: Size
    let fps: Double
    let duration: Double
    let background: Color
    let conform: Conform
    let colorSpace: ColorSpace
    let peak: Double?
    let compositing: Compositing
    let shutter: Shutter

    var frame: Rectangle {
        Rectangle(x: 0, y: 0, width: size.width, height: size.height)
    }

    // The sequence's peak in cd/m²: its `peak` for `rec2100-pq`, and its colour space's otherwise.
    var peakLuminance: Double {
        peak ?? colorSpace.peakLuminance
    }

    // How its output is encoded, clipped to its colour space's gamut and its peak.
    var output: ColorConversion {
        ColorConversion(space: colorSpace, peak: peakLuminance)
    }

    // The number of output frames: frame k is drawn at k / fps for every k whose time, measured to the microsecond, is
    // before `duration`, and frame 0 always, so the output lasts `duration` to within one frame and its last frame is
    // inside the sequence.
    var frameCount: Int {
        let end = duration.roundedTime
        var count = 1
        while frameTime(count).roundedTime < end {
            count += 1
        }

        return count
    }

    // MARK: - Initializer
    init(
        size: Size,
        fps: Double,
        duration: Double,
        background: Color,
        conform: Conform,
        colorSpace: ColorSpace = .srgb,
        peak: Double? = nil,
        compositing: Compositing = .encoded,
        shutter: Shutter = .default
    ) {
        self.size = size
        self.fps = fps
        self.duration = duration
        self.background = background
        self.conform = conform
        self.colorSpace = colorSpace
        self.peak = peak
        self.compositing = compositing
        self.shutter = shutter
    }

    // MARK: - Public
    func frameTime(_ index: Int) -> Double {
        Double(index) / fps
    }

    // MARK: - Private
}
