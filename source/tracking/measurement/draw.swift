// Draws a still and writes the frames of a video that scrolls it upward by whole pixels: frame i is the still cropped
// at the i-th offset. `list` is rows 130 pixels apart, each an icon, a bold title line and a grey subtitle line, `same`
// is that list with every row drawn as its first, and `scatter` is shapes and words of random sizes, greys and places
// that repeats nothing.
//
//   swiftc -O draw.swift -o draw
//   draw <list|same|scatter> <width> <frame height> <still height> <offsets file> <out dir>
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct Generator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

let arguments = CommandLine.arguments
let kind = arguments[1]
let width = Int(arguments[2])!
let frameHeight = Int(arguments[3])!
let stillHeight = Int(arguments[4])!
let offsets = try String(contentsOfFile: arguments[5], encoding: .utf8).split(separator: "\n").map { Int($0)! }
let out = URL(fileURLWithPath: arguments[6])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

let context = CGContext(
    data: nil, width: width, height: stillHeight, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
)!

func grey(_ level: Double) -> CGColor {
    CGColor(srgbRed: level / 255, green: level / 255, blue: level / 255, alpha: 1)
}

func fill(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ level: Double) {
    context.setFillColor(grey(level))
    context.fill(CGRect(x: x, y: Double(stillHeight) - y - height, width: width, height: height))
}

func text(_ string: String, _ font: String, _ size: Double, _ x: Double, _ y: Double, _ level: Double) {
    let font = CTFontCreateWithName(font as CFString, size, nil)
    let attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): grey(level)
    ]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes))
    var ascent: CGFloat = 0
    var descent: CGFloat = 0
    _ = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
    context.textPosition = CGPoint(x: x, y: Double(stillHeight) - y - ascent)
    CTLineDraw(line, context)
}

switch kind {
case "list", "same":
    fill(0, 0, Double(width), Double(stillHeight), 255)
    for index in 0..<(stillHeight / 130 + 1) {
        let top = Double(index * 130)
        let row = kind == "same" ? 0 : index
        fill(40, top + 25, 80, 80, Double(60 + (row * 37) % 150))
        text("Order \(row * 7 + 3) shipped to \(["Seoul", "Busan", "Incheon", "Daegu"][row % 4])",
             "Helvetica-Bold", 40, 150, top + 18, 0)
        text("Arrives in \(row % 5 + 1) days, tracking \(100_000 + row * 7919)", "Helvetica", 30, 150, top + 72, 120)
    }

case "scatter":
    var generator = Generator(state: 42)
    fill(0, 0, Double(width), Double(stillHeight), 250)
    let words = ["alpha", "Total", "shipping", "Receipt", "42.00", "frames", "Seoul", "edit", "Clip", "zoom"]
    let count = 500 * width * stillHeight / (1080 * 3320)
    for _ in 0..<count {
        let x = Double.random(in: -50...Double(width - 30), using: &generator)
        let y = Double.random(in: -50...Double(stillHeight), using: &generator)
        let level = Double.random(in: 0...255, using: &generator)
        if Bool.random(using: &generator) {
            fill(x, y, .random(in: 10...160, using: &generator), .random(in: 10...120, using: &generator), level)
        } else {
            text(words.randomElement(using: &generator)!, "Helvetica", .random(in: 18...70, using: &generator), x, y, level)
        }
    }

default:
    fatalError("unknown still \(kind)")
}

let still = context.makeImage()!
for (index, offset) in offsets.enumerated() {
    let frame = still.cropping(to: CGRect(x: 0, y: offset, width: width, height: frameHeight))!
    let url = out.appendingPathComponent(String(format: "frame%05d.png", index))
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, frame, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("could not write \(url.path)") }
}
