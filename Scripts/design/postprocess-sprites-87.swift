// SKY-87 post-processing: fixes the user-supplied sprites' sizes and transparency.
// - npc-ship.png, hull-2.png: rescale to exactly 80x80 (ship pipeline's validated size)
// - hit.png: rescale 512 -> 128
// - projectile.png: trim to content, square, rescale to 64, feather edges to clear corners
// - star.png: radial corona feather so the frame corners are transparent
// Originals are backed up to design/proposal/87-originals/ before overwriting.
// Also writes design/proposal/87-preview.png: a contact sheet over the game background.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func loadImage(_ path: String) -> CGImage? {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(src, 0, nil)
}

func loadPixels(_ path: String) -> (w: Int, h: Int, buf: [UInt8])? {
    guard let img = loadImage(path) else { return nil }
    let w = img.width, h = img.height
    var buf = [UInt8](repeating: 0, count: w * h * 4)
    buf.withUnsafeMutableBytes { raw in
        let ctx = CGContext(
            data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    }
    return (w, h, buf)
}

func writePNG(_ pixels: [UInt8], w: Int, h: Int, to url: URL) throws {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let data = Data(pixels) as CFData
    let image = CGImage(
        width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
        space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: CGDataProvider(data: data)!, decode: nil, shouldInterpolate: false,
        intent: .defaultIntent)!
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
}

func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
    let t = min(1, max(0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)
}

func bbox(_ w: Int, _ h: Int, _ buf: [UInt8]) -> (minX: Int, minY: Int, maxX: Int, maxY: Int)? {
    var minX = w, maxX = -1, minY = h, maxY = -1
    for y in 0..<h {
        for x in 0..<w {
            if buf[(y * w + x) * 4 + 3] > 0 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
    }
    return maxX < 0 ? nil : (minX, minY, maxX, maxY)
}

func cornersClear(_ w: Int, _ h: Int, _ buf: [UInt8]) -> Bool {
    [0, w - 1, (h - 1) * w, h * w - 1].allSatisfy { buf[$0 * 4 + 3] == 0 }
}

enum Mode {
    case rescale
    case trimFit(feather: Double)   // feather = fraction of target size
    case radialFeather(fade: Double) // fade = fraction of half-size
}

func process(_ name: String, target: Int, mode: Mode) throws {
    let path = "design/sprites/" + name
    let backup = URL(fileURLWithPath: "design/proposal/87-originals/" + name)
    let dstURL = URL(fileURLWithPath: path)
    guard let img = loadImage(path), let (w, h, buf) = loadPixels(path) else {
        print("\(name): UNREADABLE"); return
    }
    try FileManager.default.createDirectory(at: URL(fileURLWithPath: "design/proposal/87-originals"),
                                            withIntermediateDirectories: true)
    if !FileManager.default.fileExists(atPath: backup.path) {
        try FileManager.default.copyItem(at: URL(fileURLWithPath: path), to: backup)
    }

    var drawImage = img
    var featherPx = 0.0
    var radialFade = 0.0
    switch mode {
    case .rescale:
        break
    case .trimFit(let feather):
        guard let b = bbox(w, h, buf) else { print("\(name): empty"); return }
        let side = max(b.maxX - b.minX, b.maxY - b.minY) + 1
        var cx = (b.minX + b.maxX) / 2, cy = (b.minY + b.maxY) / 2
        let half = side / 2
        // clamp the square crop to the source bounds
        var x0 = cx - half, y0 = cy - half
        x0 = min(max(0, x0), w - side); y0 = min(max(0, y0), h - side)
        let rect = CGRect(x: x0, y: y0, width: side, height: side)
        guard let cropped = img.cropping(to: rect) else { print("\(name): crop failed"); return }
        drawImage = cropped
        cx = 0; cy = 0
        featherPx = Double(target) * feather
    case .radialFeather(let fade):
        radialFade = fade
    }

    var out = [UInt8](repeating: 0, count: target * target * 4)
    out.withUnsafeMutableBytes { raw in
        let ctx = CGContext(
            data: raw.baseAddress, width: target, height: target, bitsPerComponent: 8, bytesPerRow: target * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        ctx.draw(drawImage, in: CGRect(x: 0, y: 0, width: target, height: target))
    }

    // alpha feathering (premultiplied rgb scales with alpha, so one factor per pixel)
    if featherPx > 0 || radialFade > 0 {
        let half = Double(target) / 2
        for y in 0..<target {
            for x in 0..<target {
                let i = (y * target + x) * 4
                if out[i + 3] == 0 { continue }
                var factor = 1.0
                if featherPx > 0 {
                    let edge = min(Double(x), Double(y), Double(target - 1 - x), Double(target - 1 - y))
                    factor *= smoothstep(0, featherPx, edge)
                }
                if radialFade > 0 {
                    let dx = Double(x) + 0.5 - half, dy = Double(y) + 0.5 - half
                    let d = (dx * dx + dy * dy).squareRoot() / half
                    factor *= smoothstep(1.0, 1.0 - radialFade, d)
                }
                out[i + 3] = UInt8((Double(out[i + 3]) * factor).rounded())
                for ch in 0...2 {
                    out[i + ch] = UInt8((Double(out[i + ch]) * factor).rounded())
                }
            }
        }
    }

    try writePNG(out, w: target, h: target, to: dstURL)
    guard let (_, _, back) = loadPixels(path) else { print("\(name): re-read failed"); return }
    let b = bbox(target, target, back) ?? (0, 0, -1, -1)
    let origCorners = [buf[3], buf[(w - 1) * 4 + 3], buf[(h - 1) * w * 4 + 3], buf[(h * w - 1) * 4 + 3]]
    print("\(name): \(w)x\(h) (orig corner alpha \(origCorners.map(Int.init))) -> \(target)x\(target), " +
          "corners clear: \(cornersClear(target, target, back)), content (\(b.minX),\(b.minY))..(\(b.maxX),\(b.maxY))")
}

// MARK: - Preview contact sheet

func makePreview() throws {
    let cell = 340, cols = 4, rows = 3
    let W = cell * cols, H = cell * rows
    var buf = [UInt8](repeating: 0, count: W * H * 4)
    buf.withUnsafeMutableBytes { raw in
        let ctx = CGContext(
            data: raw.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        if let bg = loadImage("design/backgrounds/space.jpg") {
            ctx.draw(bg, in: CGRect(x: 0, y: 0, width: W, height: H))
        }
        let cells: [(String, CGFloat)] = [
            ("star", 300), ("station", 300), ("explosion", 300), ("jump", 300),
            ("planet", 300), ("ship", 160), ("npc-ship", 160), ("hull-2", 160),
            ("projectile", 200), ("hit", 200), ("canister", 200), ("../icons/app-icon-ios-foreground", 160),
        ]
        for (idx, entry) in cells.enumerated() {
            guard let img = loadImage("design/sprites/\(entry.0).png") else {
                print("preview: missing \(entry.0)"); continue
            }
            let cx = CGFloat((idx % cols) * cell + cell / 2)
            let cy = CGFloat((idx / cols) * cell + cell / 2)
            let s = entry.1
            ctx.draw(img, in: CGRect(x: cx - s / 2, y: cy - s / 2, width: s, height: s))
        }
    }
    try writePNG(buf, w: W, h: H, to: URL(fileURLWithPath: "design/proposal/87-preview.png"))
    print("preview: design/proposal/87-preview.png (\(W)x\(H))")
}

try process("npc-ship.png", target: 80, mode: .rescale)
try process("hull-2.png", target: 80, mode: .rescale)
try process("hit.png", target: 128, mode: .rescale)
try process("projectile.png", target: 64, mode: .trimFit(feather: 0.06))
try process("star.png", target: 1024, mode: .radialFeather(fade: 0.10))
try makePreview()
