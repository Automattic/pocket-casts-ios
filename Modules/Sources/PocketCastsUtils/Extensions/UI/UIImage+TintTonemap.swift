import UIKit

extension UIImage {
    /// Returns a grayscale copy tuned for the system's desaturated tint rendering, where only the
    /// lightness of each pixel survives.
    ///
    /// Plain luminance flattens covers whose colors have similar luminance, like a red background with
    /// white text, or a gradient that ends in the same white as the logo on it. This pass:
    /// - lifts saturated colors so they stay apart from neutral grays of the same luminance,
    /// - stretches the tonal range so every cover uses the full range from black to white,
    /// - moves the median toward mid-gray so the result is neither too dark nor too light,
    /// - adds a little local contrast so neighboring light areas stay distinguishable.
    ///
    /// Transparency in the source image is preserved.
    public func tonemappedForTinting(maxDimension: CGFloat = 384) -> UIImage? {
        guard let cgImage else { return nil }

        let scale = min(1, maxDimension / CGFloat(max(cgImage.width, cgImage.height)))
        let width = max(1, Int((CGFloat(cgImage.width) * scale).rounded()))
        let height = max(1, Int((CGFloat(cgImage.height) * scale).rounded()))
        let pixelCount = width * height

        var pixels = [UInt8](repeating: 0, count: pixelCount * 4)
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: bitmapInfo
            ) else { return false }
            context.interpolationQuality = .high
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }

        var lightness = [Float](repeating: 0, count: pixelCount)
        for index in 0..<pixelCount {
            let alpha = Float(pixels[index * 4 + 3]) / 255
            guard alpha > 0 else { continue }
            let red = min(1, Float(pixels[index * 4]) / 255 / alpha)
            let green = min(1, Float(pixels[index * 4 + 1]) / 255 / alpha)
            let blue = min(1, Float(pixels[index * 4 + 2]) / 255 / alpha)
            let luma = 0.2126 * red + 0.7152 * green + 0.0722 * blue
            let chroma = max(red, green, blue) - min(red, green, blue)
            lightness[index] = min(1, luma + Self.chromaLift * chroma * (1 - luma))
        }

        stretchTonalRange(&lightness)
        applyLocalContrast(&lightness, width: width, height: height)

        for index in 0..<pixelCount {
            let alpha = Float(pixels[index * 4 + 3])
            let value = UInt8((lightness[index] * alpha).rounded())
            pixels[index * 4] = value
            pixels[index * 4 + 1] = value
            pixels[index * 4 + 2] = value
        }

        let output = pixels.withUnsafeMutableBytes { buffer -> CGImage? in
            CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: bitmapInfo
            )?.makeImage()
        }
        return output.map { UIImage(cgImage: $0, scale: 1, orientation: imageOrientation) }
    }

    private static let chromaLift: Float = 0.3
    private static let lowPercentile: Float = 0.01
    private static let highPercentile: Float = 0.995
    private static let minimumRange: Float = 0.08
    private static let targetMedian: Float = 0.5
    private static let localContrastAmount: Float = 0.7
    private static let localContrastRadiusRatio: Float = 0.08

    private func stretchTonalRange(_ values: inout [Float]) {
        let low = percentile(of: values, Self.lowPercentile)
        let high = max(percentile(of: values, Self.highPercentile), low + Self.minimumRange)
        for index in values.indices {
            values[index] = min(1, max(0, (values[index] - low) / (high - low)))
        }

        let median = percentile(of: values, 0.5)
        guard median > 0.02, median < 0.98 else { return }
        let gamma = min(1.8, max(0.55, log(Self.targetMedian) / log(median)))
        for index in values.indices {
            values[index] = pow(values[index], gamma)
        }
    }

    private func applyLocalContrast(_ values: inout [Float], width: Int, height: Int) {
        let radius = max(1, Int((Float(max(width, height)) * Self.localContrastRadiusRatio).rounded()))
        var blurred = values
        var scratch = values
        for _ in 0..<3 {
            boxBlur(&blurred, scratch: &scratch, width: width, height: height, radius: radius)
        }
        for index in values.indices {
            values[index] = min(1, max(0, values[index] + Self.localContrastAmount * (values[index] - blurred[index])))
        }
    }

    private func percentile(of values: [Float], _ fraction: Float) -> Float {
        let binCount = 256
        var histogram = [Int](repeating: 0, count: binCount)
        for value in values {
            histogram[min(binCount - 1, max(0, Int(value * Float(binCount - 1))))] += 1
        }
        let target = Int(fraction * Float(values.count - 1))
        var cumulative = 0
        for (bin, count) in histogram.enumerated() {
            cumulative += count
            if cumulative > target {
                return Float(bin) / Float(binCount - 1)
            }
        }
        return 1
    }

    private func boxBlur(_ values: inout [Float], scratch: inout [Float], width: Int, height: Int, radius: Int) {
        for y in 0..<height {
            let row = y * width
            for x in 0..<width {
                let start = max(0, x - radius)
                let end = min(width - 1, x + radius)
                var sum: Float = 0
                for k in start...end { sum += values[row + k] }
                scratch[row + x] = sum / Float(end - start + 1)
            }
        }
        for x in 0..<width {
            for y in 0..<height {
                let start = max(0, y - radius)
                let end = min(height - 1, y + radius)
                var sum: Float = 0
                for k in start...end { sum += scratch[k * width + x] }
                values[y * width + x] = sum / Float(end - start + 1)
            }
        }
    }
}
