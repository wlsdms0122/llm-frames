//
//  ScrolledList.swift
//  TrackingTests
//
//  Created by JSilver on 12/3/26.
//

import Foundation
@testable import Tracking

// A list on white whose rows lie `spacing` pixels apart, each a grey square and two lines of text, scrolled up by an
// offset. The rows differ in their square's grey and in the numbers of their text, or are all drawn the same where
// `isRepeating`. A row spans 620 pixels from 10 pixels in, so the list is drawn for pictures 640 pixels wide.
struct ScrolledList: Sendable {
    // MARK: - Property
    let spacing: Double
    let isRepeating: Bool

    // MARK: - Initializer
    init(
        spacing: Double,
        isRepeating: Bool
    ) {
        self.spacing = spacing
        self.isRepeating = isRepeating
    }

    // MARK: - Public
    func draw(
        on canvas: Canvas,
        scrolledBy offset: Double
    ) {
        canvas.fill(red: 255, green: 255, blue: 255)
        let first = Int((offset / spacing).rounded(.down))
        let last = Int(((offset + canvas.size.height) / spacing).rounded(.up))
        for index in first...last {
            let top = Double(index) * spacing - offset
            let number = isRepeating ? 0 : index
            let grey = Double(60 + (number * 37) % 150)
            canvas.fill(Rectangle(x: 20, y: top + 15, width: 40, height: 40), red: grey, green: grey, blue: grey)
            canvas.draw("Order \(number * 7 + 3) shipped to Seoul", font: "Helvetica-Bold", size: 22, x: 80, y: top + 10)
            canvas.draw(
                "Arrives in \(number % 5 + 1) days, tracking \(100_000 + number * 7919)",
                font: "Helvetica",
                size: 16,
                x: 80,
                y: top + 40,
                gray: 120
            )
        }
    }

    // Row `index`, counted from the top of the list, where it lies with the list scrolled by `offset`.
    func row(
        _ index: Int,
        scrolledBy offset: Double
    ) -> Rectangle {
        Rectangle(x: 10, y: Double(index) * spacing - offset, width: 620, height: spacing)
    }
}
