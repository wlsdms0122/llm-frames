//
//  SampleKernelSource.swift
//  FramesQuartz
//
//  Created by JSilver on 11/30/26.
//

// The Metal functions of the mean of a frame's sample pictures (FRAMES-29): the sum of two premultiplied pictures,
// component by component, and a sum divided by the number of pictures.
enum SampleKernelSource {
    static let text = """
        [[stitchable]] float4 sampleSum(sample_t sum, sample_t picture) {
            return sum + picture;
        }

        [[stitchable]] float4 sampleMean(sample_t sum, float count) {
            return sum / count;
        }
        """
}
