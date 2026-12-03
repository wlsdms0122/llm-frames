//
//  ArgumentParserTests.swift
//  OCRTests
//
//  Created by JSilver on 11/28/26.
//

import Testing

@testable import OCR

@Suite("ArgumentParser Tests")
struct ArgumentParserTests {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Test
    @Test("every option is read, and frames' global options are kept in order for the commands the tool runs")
    func readsOptions() throws {
        // Given
        let arguments = [
            "--decoder", "avfoundation", "--memory", "2GB", "/abs/clip.mov", "--from", "0.5", "--to", "2",
            "--step", "0.25", "--languages", "ko-KR,en-US", "--color-space", "display-p3", "--json"
        ]
        let sut = ArgumentParser()

        // When
        let invocation = try sut.invocation(of: arguments)

        // Then
        #expect(invocation == .recognize(RecognizeOptions(
            media: "/abs/clip.mov",
            selection: .range(FrameRange(from: 0.5, to: 2, step: 0.25)),
            languages: ["ko-KR", "en-US"].compactMap(LanguageTag.init),
            colorSpace: "display-p3",
            isMachineOutput: true,
            globalOptions: ["--decoder", "avfoundation", "--memory", "2GB"]
        )))
    }

    @Test("a medium alone is read at the start, and --at, --fps and --page are read as given")
    func readsSelection() throws {
        // Given
        let sut = ArgumentParser()

        // When
        let start = try sut.invocation(of: ["/abs/card.png"])
        let at = try sut.invocation(of: ["/abs/frames", "--fps", "24", "--at", "1.5"])
        let page = try sut.invocation(of: ["/abs/deck.pdf", "--page", "2"])

        // Then
        #expect(start == .recognize(RecognizeOptions(media: "/abs/card.png")))
        #expect(at == .recognize(RecognizeOptions(media: "/abs/frames", fps: 24, selection: .at(1.5))))
        #expect(page == .recognize(RecognizeOptions(media: "/abs/deck.pdf", page: 2)))
    }

    @Test("--help anywhere asks for the help")
    func readsHelp() throws {
        // Given
        let sut = ArgumentParser()

        // When
        let invocation = try sut.invocation(of: ["/abs/card.png", "--help"])

        // Then
        #expect(invocation == .help)
    }

    @Test(
        "a command line the tool cannot read stops, naming what is wrong",
        arguments: [
            ([], "missing <image | pdf | video | image sequence>"),
            (["card.png"], #"<image | pdf | video | image sequence> "card.png" is not an absolute path, and paths are absolute"#),
            (["/abs/a.png", "/abs/b.png"], #"unexpected argument "/abs/b.png""#),
            (
                ["/abs/a.png", "--tracker", "point"],
                #"unknown option "--tracker". Allowed: --fps, --page, --at, --from, --to, --step, --languages, "#
                    + "--color-space, --json, --help"
            ),
            (["/abs/a.png", "--at"], "--at takes a value, <t>"),
            (["/abs/a.png", "--json", "--json"], "--json is given more than once"),
            (["/abs/a.png", "--at", "1", "--at", "2"], "--at is given more than once"),
            (["/abs/a.mov", "--at", "x"], #"--at "x" is not a number of seconds"#),
            (["/abs/a.mov", "--at", "inf"], #"--at "inf" is not a number of seconds"#),
            (["/abs/frames", "--fps", "0"], #"--fps "0" is not a number above 0"#),
            (["/abs/a.pdf", "--page", "0"], #"--page "0" is not a whole number from 1"#),
            (["/abs/a.png", "--languages", "en_US"], #"--languages "en_US" is not BCP 47 tags separated by commas"#),
            (["/abs/a.mov", "--at", "1", "--to", "2"], "--at and --to are not given together"),
            (["/abs/a.mov", "--from", "1"], "missing --step <s>")
        ]
    )
    func refusesArguments(
        arguments: [String],
        message: String
    ) {
        // Given
        let sut = ArgumentParser()

        // When
        let error = #expect(throws: RecognizeError.self) { try sut.invocation(of: arguments) }

        // Then
        #expect(error?.description == message)
    }

    // MARK: - Private
}
