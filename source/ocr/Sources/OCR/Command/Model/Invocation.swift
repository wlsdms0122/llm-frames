//
//  Invocation.swift
//  OCR
//
//  Created by JSilver on 11/28/26.
//

// What a command line asks for: the help, or the recognition its options describe.
enum Invocation: Equatable, Sendable {
    case help
    case recognize(RecognizeOptions)
}
