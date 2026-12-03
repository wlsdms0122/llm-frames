//
//  main.swift
//  OCRTool
//
//  Created by JSilver on 11/28/26.
//

import Foundation
import OCR

let code = RecognizeTool().run(
    arguments: Array(CommandLine.arguments.dropFirst()),
    environment: ProcessInfo.processInfo.environment
)
exit(code)
