//
//  GradientDrawer.swift
//  FramesQuartz
//
//  Created by JSilver on 11/19/26.
//

import CoreGraphics
import Frames

// Paints a gradient over the context's clip in the item's own coordinates, so the transform carries it with the
// geometry and a radial gradient is drawn as an ellipse where the axes are scaled apart. An elliptical gradient is the
// circle of radius 1 about the origin under the map that scales it to its semi-axes and moves it to its centre, which
// composes with the item's transform. Past its ends it holds its end colours. Its colours are interpolated on the
// encoded form, their home (FRAMES-26), and converted to the context's form pixel by pixel. A degenerate gradient
// paints its last stop's colour.
struct GradientDrawer {
    // MARK: - Property
    // MARK: - Initializer
    // MARK: - Public
    func draw(
        _ gradient: Gradient,
        in context: CGContext
    ) {
        guard !gradient.isDegenerate, let function = GradientRamp(gradient).function() else {
            guard let last = gradient.stops.last else { return }

            context.setFillColor(last.color.cgColor)
            context.fill(context.boundingBoxOfClipPath)
            return
        }

        let (shading, space): (CGShading?, CGAffineTransform) = switch gradient.shape {
        case let .linear(from, to):
            (
                CGShading(
                    axialSpace: WorkingSpace.encoded,
                    start: CGPoint(x: from.x, y: from.y),
                    end: CGPoint(x: to.x, y: to.y),
                    function: function,
                    extendStart: true,
                    extendEnd: true
                ),
                .identity
            )

        case let .radial(center, .circle(radius)):
            (radial(about: CGPoint(x: center.x, y: center.y), radius: radius, function: function), .identity)

        case let .radial(center, .ellipse(x, y)):
            (
                radial(about: .zero, radius: 1, function: function),
                CGAffineTransform(a: x, b: 0, c: 0, d: y, tx: center.x, ty: center.y)
            )
        }
        guard let shading else { return }

        context.saveGState()
        context.concatenate(space)
        context.drawShading(shading)
        context.restoreGState()
    }

    // MARK: - Private
    private func radial(
        about center: CGPoint,
        radius: Double,
        function: CGFunction
    ) -> CGShading? {
        CGShading(
            radialSpace: WorkingSpace.encoded,
            start: center,
            startRadius: 0,
            end: center,
            endRadius: CGFloat(radius),
            function: function,
            extendStart: true,
            extendEnd: true
        )
    }
}
