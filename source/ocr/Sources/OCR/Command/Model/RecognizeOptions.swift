//
//  RecognizeOptions.swift
//  OCR
//
//  Created by JSilver on 11/17/26.
//

// The arguments of `ocr/recognize`: the medium, how it is read, and frames' global options, which frames writes before
// the tool's own arguments and which every frames command the tool runs is given.
struct RecognizeOptions: Equatable, Sendable {
    // MARK: - Property
    let media: String
    let fps: Double?
    let page: Int?
    let selection: TimeSelection
    let languages: [LanguageTag]?
    // The name passed to `frames extract --color-space`, which frames checks.
    let colorSpace: String?
    let isMachineOutput: Bool
    // Each global option and its value as written, in order.
    let globalOptions: [String]

    // MARK: - Initializer
    init(
        media: String,
        fps: Double? = nil,
        page: Int? = nil,
        selection: TimeSelection = .start,
        languages: [LanguageTag]? = nil,
        colorSpace: String? = nil,
        isMachineOutput: Bool = false,
        globalOptions: [String] = []
    ) {
        self.media = media
        self.fps = fps
        self.page = page
        self.selection = selection
        self.languages = languages
        self.colorSpace = colorSpace
        self.isMachineOutput = isMachineOutput
        self.globalOptions = globalOptions
    }

    // MARK: - Public
    // MARK: - Private
}
