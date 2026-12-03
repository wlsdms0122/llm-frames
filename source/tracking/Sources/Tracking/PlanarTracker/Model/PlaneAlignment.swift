//
//  PlaneAlignment.swift
//  Tracking
//
//  Created by JSilver on 11/22/26.
//

import simd

// Where a template lies on a frame: the homography from the target's frame to this one in media pixels, the gain and
// bias that take the template's values to the frame's, the zero-mean normalised cross-correlation of the template
// with the frame over the pixels the robust weights keep, from -1 to 1, and the share of the variance of the
// template's values that its inliers hold, the pixels whose residuals lie within Tukey's band of the noise and the
// residual of their edge placed a quarter of a pixel off, from 0 to 1.
struct PlaneAlignment: Sendable {
    // MARK: - Property
    // Scaled to w = 1 at the target's centroid, so the target's centroid lies in front of the horizon.
    let homography: simd_double3x3
    let gain: Double
    let bias: Double
    let correlation: Double
    let inlierVarianceShare: Double

    // MARK: - Initializer
    init(
        homography: simd_double3x3,
        gain: Double,
        bias: Double,
        correlation: Double,
        inlierVarianceShare: Double
    ) {
        self.homography = homography
        self.gain = gain
        self.bias = bias
        self.correlation = correlation
        self.inlierVarianceShare = inlierVarianceShare
    }

    // MARK: - Public
    // MARK: - Private
}
