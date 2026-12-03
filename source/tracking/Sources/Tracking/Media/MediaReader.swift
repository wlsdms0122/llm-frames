//
//  MediaReader.swift
//  Tracking
//
//  Created by JSilver on 11/28/26.
//

// Reads a medium's frames and their analysis pictures.
protocol MediaReader {
    // The frames of `media`. A medium that is neither a video nor an image sequence stops.
    func frames(of media: MediaArgument) throws -> MediumFrames

    // The analysis pictures of the frames of `media` at `frameTimes`, read in the colour space `colorSpace` names
    // where it is given, and as the file's tags say otherwise.
    func pictures(
        of media: MediaArgument,
        frameTimes: [Double],
        colorSpace: String?
    ) -> any PictureSource
}
