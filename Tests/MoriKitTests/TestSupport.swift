import CoreGraphics
import CoreImage
import MoriKit

enum TestSupport {
    /// A face built by hand (no photo): box in the middle of the image, estimated regions.
    static func syntheticFace(box: CGRect = CGRect(x: 0.3, y: 0.3, width: 0.4, height: 0.4)) -> Face {
        BoundingBoxFaceEstimator.estimatedFace(boundingBox: box)
    }

    /// A smooth colour gradient with some structure so differences would show up.
    static func syntheticImage(width: Int = 256, height: Int = 256) -> CIImage {
        let extent = CGRect(x: 0, y: 0, width: width, height: height)
        let gradient = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: 0),
            "inputPoint1": CIVector(x: CGFloat(width), y: CGFloat(height)),
            "inputColor0": CIColor(red: 0.9, green: 0.7, blue: 0.6),
            "inputColor1": CIColor(red: 0.3, green: 0.4, blue: 0.8),
        ])!.outputImage!.cropped(to: extent)
        let stripes = CIFilter(name: "CIStripesGenerator", parameters: [
            "inputCenter": CIVector(x: 0, y: 0),
            "inputColor0": CIColor(red: 0, green: 0, blue: 0, alpha: 0.15),
            "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 0),
            "inputWidth": 9, "inputSharpness": 0.5,
        ])!.outputImage!.cropped(to: extent)
        return stripes.composited(over: gradient)
    }

    static func rgba(_ image: CIImage, context: CIContext = CIContext(options: [.useSoftwareRenderer: true])) -> [UInt8] {
        let e = image.extent
        var px = [UInt8](repeating: 0, count: Int(e.width * e.height) * 4)
        context.render(image, toBitmap: &px, rowBytes: Int(e.width) * 4, bounds: e,
                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        return px
    }

    static func maxDifference(_ a: [UInt8], _ b: [UInt8]) -> Int {
        precondition(a.count == b.count)
        return zip(a, b).map { abs(Int($0) - Int($1)) }.max() ?? 0
    }
}
