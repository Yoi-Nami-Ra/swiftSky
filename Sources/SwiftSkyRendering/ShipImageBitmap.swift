import CoreGraphics
import Foundation
import ImageIO

/// Why the ship image could not be decoded (007 FR-005). The renderer turns each into
/// `RendererError.shipImageUnavailable(reason:)`.
enum ShipImageError: Error, Equatable, Sendable {
    /// There is no file at the URL.
    case missing

    /// The file exists but is not an image ImageIO can read.
    case undecodable

    /// The image decoded, but it is not the expected square size.
    case wrongSize(width: Int, height: Int)
}

/// The ship image, decoded once on the CPU and ready to upload (007 FR-002–FR-004, research R2, R3).
///
/// Separate from the GPU texture it becomes, as `GlyphAtlasBitmap` is, so the headless tests can check
/// the decoding without a graphics device.
///
/// Four bytes per pixel, RGBA, row-major, top row first — the image's top edge is the ship's front
/// (005 FR-010). Colours are sRGB-encoded and **premultiplied**: every colour byte is at most its alpha
/// byte. That is what Core Graphics produces when it draws the file, and what, sampled from an sRGB
/// texture and blended `one` / `oneMinusSourceAlpha`, reproduces Core Graphics' own result over black
/// (research R3).
///
/// Built once at renderer initialisation (007 FR-003): it allocates the byte array and is never called
/// on the frame path.
struct ShipImageBitmap: Sendable {
    /// The image's width and height in pixels: 80, which is 40 points at 2× (005 FR-009).
    static let sizePixels = 80

    /// The copy shipped in the rendering layer's resource bundle, byte-identical to
    /// `design/sprites/ship.png` (research R1). `nil` if the bundle lacks it.
    static var bundledURL: URL? {
        Bundle.module.url(forResource: "ship", withExtension: "png")
    }

    let widthPixels: Int
    let heightPixels: Int
    let bytes: [UInt8]

    /// Decodes the image at `url`, whatever its bit depth and colour space, into 8-bit premultiplied
    /// sRGB — the ship's decode with the expected square size as a parameter, so the bodies' 1,024 ×
    /// 1,024 sprites reuse the same path and error mapping (024 research R8, FR-011).
    ///
    /// - Parameter expectedSize: the square edge the image must have, in pixels. The ship passes 80
    ///   (005 FR-009); the bodies pass 1,024 (SKY-87's art).
    init(contentsOf url: URL, expectedSize: Int) throws(ShipImageError) {
        try self.init(contentsOf: url, expectedWidth: expectedSize, expectedHeight: expectedSize)
    }

    /// The same decode for an image that need not be square: the space background (SKY-35).
    init(contentsOf url: URL, expectedWidth: Int, expectedHeight: Int) throws(ShipImageError) {
        guard FileManager.default.fileExists(atPath: url.path) else { throw .missing }
        guard
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw .undecodable }

        guard image.width == expectedWidth, image.height == expectedHeight else {
            throw .wrongSize(width: image.width, height: image.height)
        }

        try self.init(image: image)
    }

    /// The same conversion for an image already in memory: the pause HUD's pictures (033 research R5).
    init(image: CGImage) throws(ShipImageError) {
        let (expectedWidth, expectedHeight) = (image.width, image.height)

        // Drawing into an 8-bit sRGB context converts depth and colour space in one step (research R2).
        // Same size in and out, so nothing is resampled.
        let bytesPerRow = expectedWidth * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * expectedHeight)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let space = CGColorSpace(name: CGColorSpace.sRGB),
                let context = CGContext(
                    data: buffer.baseAddress,
                    width: expectedWidth,
                    height: expectedHeight,
                    bitsPerComponent: 8,
                    bytesPerRow: bytesPerRow,
                    space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
                )
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: expectedWidth, height: expectedHeight))
            return true
        }
        guard drawn else { throw .undecodable }

        // A bitmap context's memory is laid out top row first, the same as the texture's, so the rows
        // need no flipping.
        self.widthPixels = expectedWidth
        self.heightPixels = expectedHeight
        self.bytes = pixels
    }

    /// Decodes the ship's 80 × 80 image: the parameterized init with the ship's size (007 FR-002–
    /// FR-004), so 007's call site and tests are untouched (024 research R8).
    init(contentsOf url: URL) throws(ShipImageError) {
        try self.init(contentsOf: url, expectedSize: Self.sizePixels)
    }
}
