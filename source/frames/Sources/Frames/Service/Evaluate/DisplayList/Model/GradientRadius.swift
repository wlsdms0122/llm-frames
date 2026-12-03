//
//  GradientRadius.swift
//  Frames
//
//  Created by JSilver on 11/28/26.
//

// How far a radial gradient reaches from its centre, in an item's own coordinates: the radius of a circle, or the
// horizontal and vertical semi-axes of an ellipse.
package enum GradientRadius: Equatable, Sendable {
    case circle(Double)
    case ellipse(x: Double, y: Double)
}
