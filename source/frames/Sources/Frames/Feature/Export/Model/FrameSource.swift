//
//  FrameSource.swift
//  Frames
//
//  Created by JSilver on 11/17/26.
//

// What `sheet` and `extract` take frames from: a media file by its absolute path, with the page of a PDF that `--page`
// names, nil where none is named, or an image sequence by its directory with its rate, whose times are media times, or
// a resolved document, whose times are sequence times. A media file is a video to `sheet`, which takes no `--page`, and
// to `extract` the medium its probe finds.
package enum FrameSource: Equatable, Sendable {
    case medium(path: String, page: Int?)
    case imageSequence(directory: String, fps: Double)
    case document(ResolvedSequence)
}
