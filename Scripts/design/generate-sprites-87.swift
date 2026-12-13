// SKY-87: generates the default sprites for systems, ships and effects.
// Conventions follow Scripts/design/generate-planet.swift: deterministic,
// sRGB, transparent PNGs, top-down, lit from the upper left.
//
// Usage (from the repository root):
//   swiftc -O Scripts/design/generate-sprites-87.swift -o /tmp/gen-sprites87 && /tmp/gen-sprites87
//   swift Scripts/design/generate-sprites-87.swift            (slower: unoptimised)
//
// Writes the nine sprites listed in .tickets/87.yaml into design/sprites/ and
// prints each file's measured size, content bounding box and corner transparency.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let outDir = URL(fileURLWithPath: "design/sprites", isDirectory: true)

// MARK: - Vector maths (as in generate-planet.swift)

struct V3 {
    var x, y, z: Double
    init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
    static func + (a: V3, b: V3) -> V3 { V3(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: V3, b: V3) -> V3 { V3(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: V3, s: Double) -> V3 { V3(a.x * s, a.y * s, a.z * s) }
    static func / (a: V3, s: Double) -> V3 { a * (1 / s) }
    func dot(_ b: V3) -> Double { x * b.x + y * b.y + z * b.z }
    var length: Double { dot(self).squareRoot() }
    var normalized: V3 { self * (1 / length) }
}

func mix(_ a: V3, _ b: V3, _ t: Double) -> V3 { a + (b - a) * t }
func clamp01(_ v: Double) -> Double { min(1, max(0, v)) }
func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
    let t = clamp01((x - e0) / (e1 - e0))
    return t * t * (3 - 2 * t)
}
func srgb(_ r: Double, _ g: Double, _ b: Double) -> V3 {
    func lin(_ c: Double) -> Double {
        let v = c / 255
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
    return V3(lin(r), lin(g), lin(b))
}
func encode(_ v: Double) -> Double {
    let c = clamp01(v)
    return c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055
}

// MARK: - 3D value noise (as in generate-planet.swift)

struct Noise {
    let seed: UInt32
    private func hash(_ x: Int32, _ y: Int32, _ z: Int32) -> Double {
        var h = UInt32(bitPattern: x) &* 0x8DA6_B343
        h ^= UInt32(bitPattern: y) &* 0xD816_3841
        h ^= UInt32(bitPattern: z) &* 0xCB1A_B31F
        h ^= seed &* 0x2545_F491
        h ^= h >> 13
        h &*= 0x5BD1_E995
        h ^= h >> 15
        return Double(h) / Double(UInt32.max)
    }
    func value(_ p: V3) -> Double {
        let fx = floor(p.x), fy = floor(p.y), fz = floor(p.z)
        let ix = Int32(fx), iy = Int32(fy), iz = Int32(fz)
        func fade(_ t: Double) -> Double { t * t * t * (t * (t * 6 - 15) + 10) }
        let u = fade(p.x - fx), v = fade(p.y - fy), w = fade(p.z - fz)
        func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
        let c000 = hash(ix, iy, iz), c100 = hash(ix + 1, iy, iz)
        let c010 = hash(ix, iy + 1, iz), c110 = hash(ix + 1, iy + 1, iz)
        let c001 = hash(ix, iy, iz + 1), c101 = hash(ix + 1, iy, iz + 1)
        let c011 = hash(ix, iy + 1, iz + 1), c111 = hash(ix + 1, iy + 1, iz + 1)
        return lerp(
            lerp(lerp(c000, c100, u), lerp(c010, c110, u), v),
            lerp(lerp(c001, c101, u), lerp(c011, c111, u), v), w)
    }
    func fbm(_ p: V3, octaves: Int, gain: Double = 0.5) -> Double {
        var sum = 0.0, amp = 1.0, norm = 0.0, q = skew(p)
        for _ in 0..<octaves {
            sum += value(q) * amp
            norm += amp
            amp *= gain
            q = skew(q) * 2.03 + V3(17.1, -9.7, 4.3)
        }
        return sum / norm
    }
    private func skew(_ p: V3) -> V3 {
        V3(
            0.00 * p.x + 0.80 * p.y + 0.60 * p.z,
            -0.80 * p.x + 0.36 * p.y - 0.48 * p.z,
            -0.60 * p.x - 0.48 * p.y + 0.64 * p.z)
    }
}

// MARK: - PNG write / measure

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

func measure(_ url: URL) -> (w: Int, h: Int, minX: Int, minY: Int, maxX: Int, maxY: Int, cornersClear: Bool, minFull: Int)? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
    let w = image.width, h = image.height
    var buf = [UInt8](repeating: 0, count: w * h * 4)
    let ok = buf.withUnsafeMutableBytes { raw -> Bool in
        guard let ctx = CGContext(
            data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return true
    }
    if !ok { return nil }
    var minX = w, maxX = -1, minY = h, maxY = -1, darkest = 255
    for y in 0..<h {
        for x in 0..<w {
            let i = (y * w + x) * 4
            let a = buf[i + 3]
            if a == 0 { continue }
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            if a == 255 { darkest = min(darkest, Int(max(buf[i], buf[i + 1], buf[i + 2]))) }
        }
    }
    let corners = [0, w - 1, (h - 1) * w, h * w - 1].allSatisfy { buf[$0 * 4 + 3] == 0 }
    return (w, h, minX, minY, maxX, maxY, corners, darkest)
}

// MARK: - Light pass (upper-left lighting for solid sprites)

func applyLight(_ buf: inout [UInt8], w: Int, h: Int, ambient: Double) {
    for row in 0..<h {
        for col in 0..<w {
            let i = (row * w + col) * 4
            guard buf[i + 3] > 0 else { continue }
            let u = Double(col) / Double(w - 1), v = Double(row) / Double(h - 1)
            let f = ambient + (1 - ambient) * (u + v) / 2
            for ch in 0...2 {
                buf[i + ch] = UInt8(min(255, Double(buf[i + ch]) * f).rounded())
            }
        }
    }
}

// MARK: - CG canvas helpers

func rgba(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor {
    CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [r / 255, g / 255, b / 255, a])!
}
func radialGlow(_ ctx: CGContext, _ cx: Double, _ cy: Double, _ r: Double, _ inner: CGColor, _ outer: CGColor) {
    let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [inner, outer] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(grad, startCenter: CGPoint(x: cx, y: cy), startRadius: 0,
                           endCenter: CGPoint(x: cx, y: cy), endRadius: r, options: [])
}
func poly(_ ctx: CGContext, _ pts: [CGPoint]) {
    ctx.beginPath(); ctx.move(to: pts[0])
    for p in pts.dropFirst() { ctx.addLine(to: p) }
    ctx.closePath()
}
func hexPath(_ ctx: CGContext, _ r: CGFloat) {
    ctx.beginPath()
    for k in 0..<6 {
        let a = Double(k) * Double.pi / 3 + Double.pi / 6
        let p = CGPoint(x: r * CGFloat(cos(a)), y: r * CGFloat(sin(a)))
        k == 0 ? ctx.move(to: p) : ctx.addLine(to: p)
    }
    ctx.closePath()
}
func roundedRectPath(_ rect: CGRect, _ r: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil)
}

func renderCG(_ size: Int, ambient: Double, draw: (CGContext) -> Void) -> [UInt8] {
    var buf = [UInt8](repeating: 0, count: size * size * 4)
    buf.withUnsafeMutableBytes { raw in
        guard let ctx = CGContext(
            data: raw.baseAddress, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fatalError("no context") }
        draw(ctx)
    }
    applyLight(&buf, w: size, h: size, ambient: ambient)
    return buf
}

// MARK: - star.png (1024x1024): amber star disc with turbulent corona

func renderStar() -> [UInt8] {
    let size = 1024, half = Double(size) / 2
    var px = [UInt8](repeating: 0, count: size * size * 4)
    let n = Noise(seed: 8701)
    let core = srgb(255, 247, 215), mid = srgb(255, 190, 90), rim = srgb(255, 140, 55), cor = srgb(255, 150, 66)
    for row in 0..<size {
        for col in 0..<size {
            let x = (Double(col) + 0.5 - half) / half
            let y = (half - Double(row) - 0.5) / half
            let d = (x * x + y * y).squareRoot()
            let z = max(0, 1 - min(d, 1) * min(d, 1)).squareRoot()
            let dir = V3(x, y, z * 0.3)
            let gran = 1 + 0.10 * (n.fbm(dir * 3.5, octaves: 4) - 0.5) * 2
            var c = mix(core, mid, smoothstep(0.15, 0.7, d))
            c = mix(c, rim, smoothstep(0.7, 0.97, d))
            c = c * gran
            let discA = smoothstep(1.0, 0.982, d)
            let flame = 0.6 + 0.55 * n.fbm(V3(x * 2.2, y * 2.2, 0.5), octaves: 4)
            let lit = clamp01((x * 0.68 - y * 0.62 + 0.4) / 1.4)
            var corA = exp(-max(0, d - 0.985) * 11) * flame
            corA *= (0.55 + 0.45 * lit)
            // fade the corona before the frame edge so the corners stay transparent
            corA *= smoothstep(1.42, 1.28, d)
            let alpha = max(discA, corA * 0.9)
            let useCorona = corA * 0.9 > discA
            let cc = useCorona ? cor * min(1.3, flame) : c
            if alpha <= 0 { continue }
            let i = (row * size + col) * 4
            px[i + 0] = UInt8((encode(cc.x) * alpha * 255).rounded())
            px[i + 1] = UInt8((encode(cc.y) * alpha * 255).rounded())
            px[i + 2] = UInt8((encode(cc.z) * alpha * 255).rounded())
            px[i + 3] = UInt8((alpha * 255).rounded())
        }
    }
    return px
}

// MARK: - station.png (1024x1024): ring station, hub, spokes, docking bays

func drawStation(_ ctx: CGContext) {
    let C = CGPoint(x: 512, y: 512)
    // outer ring
    ctx.setFillColor(rgba(105, 106, 112))
    ctx.beginPath()
    ctx.addArc(center: C, radius: 430, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
    ctx.addArc(center: C, radius: 372, startAngle: 0, endAngle: 2 * .pi, clockwise: false)
    ctx.fillPath(using: .evenOdd)
    ctx.setStrokeColor(rgba(58, 59, 64)); ctx.setLineWidth(5)
    for r: CGFloat in [428, 374] {
        ctx.beginPath(); ctx.addArc(center: C, radius: r, startAngle: 0, endAngle: 2 * .pi, clockwise: false); ctx.strokePath()
    }
    // panel segments on the ring
    ctx.setStrokeColor(rgba(70, 71, 76, 0.6)); ctx.setLineWidth(2.5)
    for k in 0..<28 {
        let a = Double(k) / 28 * 2 * .pi
        let s = CGFloat(sin(a)), c = CGFloat(cos(a))
        ctx.beginPath()
        ctx.move(to: CGPoint(x: C.x + 378 * c, y: C.y + 378 * s))
        ctx.addLine(to: CGPoint(x: C.x + 424 * c, y: C.y + 424 * s))
        ctx.strokePath()
    }
    // spokes
    for k in 0..<4 {
        let a = Double(k) * .pi / 2 + .pi / 4
        ctx.saveGState()
        ctx.translateBy(x: C.x, y: C.y)
        ctx.rotate(by: CGFloat(a))
        ctx.setFillColor(rgba(92, 93, 98))
        ctx.addPath(roundedRectPath(CGRect(x: -27, y: -380, width: 54, height: 255), 10))
        ctx.fillPath()
        ctx.restoreGState()
    }
    // docking bays on the ring
    for k in 0..<8 {
        let a = Double(k) * .pi / 4 + .pi / 8
        ctx.saveGState()
        ctx.translateBy(x: C.x, y: C.y)
        ctx.rotate(by: CGFloat(a))
        ctx.setFillColor(rgba(156, 52, 46))
        ctx.addPath(roundedRectPath(CGRect(x: -19, y: -448, width: 38, height: 96), 8))
        ctx.fillPath()
        ctx.setStrokeColor(rgba(60, 26, 24)); ctx.setLineWidth(3)
        ctx.strokePath()
        ctx.setFillColor(rgba(60, 26, 24))
        ctx.fill(CGRect(x: -12, y: -424, width: 24, height: 8))
        ctx.restoreGState()
    }
    // hub
    ctx.setFillColor(rgba(74, 74, 80))
    ctx.beginPath(); ctx.addArc(center: C, radius: 130, startAngle: 0, endAngle: 2 * .pi, clockwise: false); ctx.fillPath()
    ctx.setFillColor(rgba(120, 121, 128))
    ctx.beginPath(); ctx.addArc(center: C, radius: 98, startAngle: 0, endAngle: 2 * .pi, clockwise: false); ctx.fillPath()
    ctx.setStrokeColor(rgba(156, 52, 46)); ctx.setLineWidth(10)
    ctx.beginPath(); ctx.addArc(center: C, radius: 112, startAngle: 0, endAngle: 2 * .pi, clockwise: false); ctx.strokePath()
    radialGlow(ctx, 512, 512, 72, rgba(205, 206, 212), rgba(88, 88, 95))
    // pale marker lights on the hub
    for k in 0..<6 {
        let a = Double(k) * .pi / 3 + 0.35
        radialGlow(ctx, 512 + 118 * cos(a), 512 + 118 * sin(a), 9,
                   rgba(150, 190, 225, 0.9), rgba(150, 190, 225, 0))
    }
}

// MARK: - npc-ship.png (80x80): angular interceptor, distinct from the player ship

func drawNpcShip(_ ctx: CGContext) {
    ctx.saveGState()
    ctx.translateBy(x: 40, y: 40)
    // hull
    poly(ctx, [CGPoint(x: 0, y: 34), CGPoint(x: 26, y: -22), CGPoint(x: 12, y: -12),
                CGPoint(x: 16, y: -30), CGPoint(x: -16, y: -30), CGPoint(x: -12, y: -12),
                CGPoint(x: -26, y: -22)])
    ctx.setFillColor(rgba(96, 98, 106)); ctx.fillPath()
    // engine glows
    radialGlow(ctx, -8, -27, 8, rgba(170, 210, 255, 0.95), rgba(80, 130, 200, 0))
    radialGlow(ctx, 8, -27, 8, rgba(170, 210, 255, 0.95), rgba(80, 130, 200, 0))
    // wing accents
    poly(ctx, [CGPoint(x: 25, y: -21), CGPoint(x: 12, y: -11), CGPoint(x: 10, y: -16), CGPoint(x: 21, y: -27)])
    ctx.setFillColor(rgba(156, 52, 46)); ctx.fillPath()
    poly(ctx, [CGPoint(x: -25, y: -21), CGPoint(x: -12, y: -11), CGPoint(x: -10, y: -16), CGPoint(x: -21, y: -27)])
    ctx.fillPath()
    // cockpit
    ctx.setFillColor(rgba(150, 175, 205))
    ctx.beginPath(); ctx.addEllipse(in: CGRect(x: -4, y: 4, width: 8, height: 16)); ctx.fillPath()
    radialGlow(ctx, 0, 12, 5, rgba(220, 235, 255, 0.9), rgba(220, 235, 255, 0))
    // outline
    poly(ctx, [CGPoint(x: 0, y: 34), CGPoint(x: 26, y: -22), CGPoint(x: 12, y: -12),
                CGPoint(x: 16, y: -30), CGPoint(x: -16, y: -30), CGPoint(x: -12, y: -12),
                CGPoint(x: -26, y: -22)])
    ctx.setStrokeColor(rgba(40, 42, 46)); ctx.setLineWidth(1.5); ctx.strokePath()
    ctx.restoreGState()
}

// MARK: - hull-2.png (80x80): bulky freighter

func drawHull2(_ ctx: CGContext) {
    ctx.saveGState()
    ctx.translateBy(x: 40, y: 40)
    // engine glows (under the hull edge)
    for ex: Double in [-16, 0, 16] {
        radialGlow(ctx, ex, -24, 7, rgba(170, 210, 255, 0.95), rgba(80, 130, 200, 0))
    }
    // body
    ctx.setFillColor(rgba(126, 118, 108))
    ctx.addPath(roundedRectPath(CGRect(x: -25, y: -22, width: 50, height: 50), 6)); ctx.fillPath()
    // nose / cockpit module
    ctx.setFillColor(rgba(96, 98, 106))
    ctx.addPath(roundedRectPath(CGRect(x: -7, y: 6, width: 14, height: 20), 4)); ctx.fillPath()
    ctx.setFillColor(rgba(150, 175, 205))
    ctx.beginPath(); ctx.addEllipse(in: CGRect(x: -3, y: 14, width: 6, height: 8)); ctx.fillPath()
    // cargo pods
    for xo: Double in [-21.5, -6.5, 8.5] {
        ctx.setFillColor(rgba(156, 52, 46))
        ctx.addPath(roundedRectPath(CGRect(x: xo, y: -14, width: 13, height: 26), 3)); ctx.fillPath()
        ctx.setStrokeColor(rgba(70, 30, 26)); ctx.setLineWidth(1); ctx.strokePath()
    }
    // outlines
    ctx.setStrokeColor(rgba(52, 48, 44)); ctx.setLineWidth(1.5)
    ctx.addPath(roundedRectPath(CGRect(x: -25, y: -22, width: 50, height: 50), 6)); ctx.strokePath()
    ctx.setStrokeColor(rgba(40, 42, 46))
    ctx.addPath(roundedRectPath(CGRect(x: -7, y: 6, width: 14, height: 20), 4)); ctx.strokePath()
    ctx.restoreGState()
}

// MARK: - projectile.png (64x64): plasma bolt, vertical

func renderProjectile() -> [UInt8] {
    let size = 64, half = Double(size) / 2
    var px = [UInt8](repeating: 0, count: size * size * 4)
    for row in 0..<size {
        for col in 0..<size {
            let ax = abs(Double(col) + 0.5 - half) / half
            let ay = abs(Double(row) + 0.5 - half) / half
            let s = pow(max(0, 1 - ay / 0.85), 1.2)
            let w0 = (1.2 + 4.2 * s) / half
            let u = ax / w0
            let core = exp(-u * u * 7)
            let glow = exp(-u * u * 2)
            var e = V3(1, 0.97, 0.9) * core * 1.6 + V3(1, 0.55, 0.2) * glow * 0.8
            var a = clamp01(s * (core + 0.4 * glow))
            let mc = max(e.x, e.y, e.z)
            if mc > 1 { e = e / mc; a = min(1, a * mc) }
            let i = (row * size + col) * 4
            px[i + 0] = UInt8((encode(e.x) * a * 255).rounded())
            px[i + 1] = UInt8((encode(e.y) * a * 255).rounded())
            px[i + 2] = UInt8((encode(e.z) * a * 255).rounded())
            px[i + 3] = UInt8((a * 255).rounded())
        }
    }
    return px
}

// MARK: - hit.png (128x128): single-frame spark burst

func renderHit() -> [UInt8] {
    let size = 128, half = Double(size) / 2
    var state: UInt64 = 875_2024
    func rnd() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double(state >> 11) / Double(1 << 53)
    }
    var rays: [(ux: Double, uy: Double, len: Double, w: Double)] = []
    for _ in 0..<16 {
        let a = rnd() * 2 * Double.pi
        rays.append((cos(a), sin(a), 34 + rnd() * 24, 2 + rnd() * 1.6))
    }
    var px = [UInt8](repeating: 0, count: size * size * 4)
    for row in 0..<size {
        for col in 0..<size {
            let dx = Double(col) + 0.5 - half
            let dy = half - Double(row) - 0.5
            let d = (dx * dx + dy * dy).squareRoot()
            let flash = exp(-pow(d / 16, 2))
            var e = V3(1, 0.93, 0.75) * flash * 1.6
            var a = flash * 0.95
            for r in rays {
                let proj = dx * r.ux + dy * r.uy
                let perp = -dx * r.uy + dy * r.ux
                if proj > 5 && proj < r.len {
                    let tp = (proj - 5) / (r.len - 5)
                    let wdt = r.w * (1 - 0.7 * tp)
                    let g = exp(-pow(perp / wdt, 2))
                    let I = pow(1 - tp, 1.4) * g
                    if I > 0.01 {
                        e = e + V3(1, 0.72, 0.35) * I
                        a = max(a, I * 0.9)
                    }
                }
            }
            let mc = max(e.x, e.y, e.z)
            if mc > 1 { e = e / mc; a = min(1, a * mc) }
            let alpha = clamp01(a)
            if alpha <= 0 { continue }
            let i = (row * size + col) * 4
            px[i + 0] = UInt8((encode(e.x) * alpha * 255).rounded())
            px[i + 1] = UInt8((encode(e.y) * alpha * 255).rounded())
            px[i + 2] = UInt8((encode(e.z) * alpha * 255).rounded())
            px[i + 3] = UInt8((alpha * 255).rounded())
        }
    }
    return px
}

// MARK: - explosion.png (512x512): single-frame fireball

func renderExplosion() -> [UInt8] {
    let size = 512, half = Double(size) / 2
    let R = 200.0
    var px = [UInt8](repeating: 0, count: size * size * 4)
    let n = Noise(seed: 8704)
    let white = srgb(255, 244, 220), orange = srgb(255, 150, 60), dark = srgb(130, 45, 20), smoke = srgb(150, 70, 35)
    for row in 0..<size {
        for col in 0..<size {
            let x = (Double(col) + 0.5 - half) / half
            let y = (half - Double(row) - 0.5) / half
            let d = (x * x + y * y).squareRoot()
            let ur = d * half / R
            let dir = d > 0 ? V3(x / d, y / d, 0.35) : V3(0, 0, 0.35)
            let edge = 0.82 + 0.36 * n.fbm(dir * 2.6, octaves: 4)
            let q = ur / edge
            var c: V3, alpha: Double
            if q < 1 {
                let mott = 0.8 + 0.4 * n.fbm(dir * 5 + V3(7, 7, 7), octaves: 5)
                c = mix(white, orange, smoothstep(0.08, 0.42, q))
                c = mix(c, dark, smoothstep(0.5, 0.95, q))
                c = c * mott + white * exp(-ur * ur * 9) * 0.5
                alpha = smoothstep(1.0, 0.94, q)
            } else {
                let t = clamp01((q - 1) / 0.9)
                alpha = 0.35 * (1 - t) * (1 - t) * (0.3 + 0.7 * n.fbm(dir * 3, octaves: 3))
                // fade the smoke before the frame edge so the corners stay transparent
                alpha *= smoothstep(1.42, 1.22, d)
                c = smoke * (1 - t * 0.5)
            }
            let al = clamp01(alpha)
            if al <= 0.004 { continue }
            let i = (row * size + col) * 4
            px[i + 0] = UInt8((encode(c.x) * al * 255).rounded())
            px[i + 1] = UInt8((encode(c.y) * al * 255).rounded())
            px[i + 2] = UInt8((encode(c.z) * al * 255).rounded())
            px[i + 3] = UInt8((al * 255).rounded())
        }
    }
    return px
}

// MARK: - canister.png (128x128): hexagonal loot canister

func drawCanister(_ ctx: CGContext) {
    ctx.saveGState()
    ctx.translateBy(x: 64, y: 64)
    hexPath(ctx, 44)
    ctx.setFillColor(rgba(120, 48, 42)); ctx.fillPath()
    ctx.setStrokeColor(rgba(60, 26, 24)); ctx.setLineWidth(3); ctx.strokePath()
    hexPath(ctx, 34)
    ctx.setFillColor(rgba(156, 52, 46)); ctx.fillPath()
    ctx.setStrokeColor(rgba(70, 30, 26)); ctx.setLineWidth(3)
    for xo: CGFloat in [-13, 13] {
        ctx.beginPath(); ctx.move(to: CGPoint(x: xo, y: -33)); ctx.addLine(to: CGPoint(x: xo, y: 33)); ctx.strokePath()
    }
    radialGlow(ctx, 0, 0, 14, rgba(170, 210, 255, 0.9), rgba(170, 210, 255, 0))
    ctx.setFillColor(rgba(225, 240, 255))
    ctx.beginPath(); ctx.addArc(center: CGPoint(x: 0, y: 0), radius: 6, startAngle: 0, endAngle: 2 * .pi, clockwise: false); ctx.fillPath()
    ctx.restoreGState()
}

// MARK: - jump.png (1024x1024): vertical jump tear with warm edge glow

func renderJump() -> [UInt8] {
    let size = 1024, half = Double(size) / 2
    var px = [UInt8](repeating: 0, count: size * size * 4)
    for row in 0..<size {
        for col in 0..<size {
            let x = (Double(col) + 0.5 - half) / half
            let y = (Double(row) + 0.5 - half) / half
            let ax = abs(x), ay = abs(y)
            let s = max(0, 1 - (ay / 0.82) * (ay / 0.82)).squareRoot()
            let coreW = (4 + 5 * s) / half
            let glowW = (18 + 30 * s) / half
            let warmW = glowW * 0.72
            let core = exp(-pow(ax / coreW, 2))
            let glow = exp(-pow(ax / glowW, 1.6))
            let warm = exp(-pow((ax - warmW) / (20 / half), 2))
            let streak = s * exp(-pow(ay / 0.18, 2)) * exp(-ax / 0.45)
            var e = V3(0.84, 0.9, 1) * core * 2.4 + V3(0.47, 0.67, 1) * glow * 1.0
                + V3(1, 0.59, 0.31) * warm * 0.5 * s + V3(0.71, 0.82, 1) * streak * 0.5
            var a = clamp01(0.5 * glow + core + streak * 0.4 + warm * 0.15 * s)
            let mc = max(e.x, e.y, e.z)
            if mc > 1 { e = e / mc; a = min(1, a * mc) }
            let al = clamp01(a)
            if al <= 0.004 { continue }
            let i = (row * size + col) * 4
            px[i + 0] = UInt8((encode(e.x) * al * 255).rounded())
            px[i + 1] = UInt8((encode(e.y) * al * 255).rounded())
            px[i + 2] = UInt8((encode(e.z) * al * 255).rounded())
            px[i + 3] = UInt8((al * 255).rounded())
        }
    }
    return px
}

// MARK: - Main

let specs: [(name: String, size: Int, render: () -> [UInt8])] = [
    ("star", 1024, renderStar),
    ("station", 1024, { renderCG(1024, ambient: 0.62, draw: drawStation) }),
    ("npc-ship", 80, { renderCG(80, ambient: 0.62, draw: drawNpcShip) }),
    ("hull-2", 80, { renderCG(80, ambient: 0.62, draw: drawHull2) }),
    ("projectile", 64, renderProjectile),
    ("hit", 128, renderHit),
    ("explosion", 512, renderExplosion),
    ("canister", 128, { renderCG(128, ambient: 0.62, draw: drawCanister) }),
    ("jump", 1024, renderJump),
]

for spec in specs {
    let buf = spec.render()
    guard buf.count == spec.size * spec.size * 4 else { fatalError("\(spec.name): bad buffer") }
    let url = outDir.appendingPathComponent(spec.name + ".png")
    try writePNG(buf, w: spec.size, h: spec.size, to: url)
    guard let m = measure(url) else { fatalError("could not read back \(url.path)") }
    print("\(spec.name).png: \(m.w)x\(m.h), content (\(m.minX),\(m.minY))..(\(m.maxX),\(m.maxY)), " +
          "corners transparent: \(m.cornersClear), darkest opaque pixel max channel: \(m.minFull)")
}
