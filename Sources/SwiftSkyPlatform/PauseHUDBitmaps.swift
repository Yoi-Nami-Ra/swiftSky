import CoreText
import SwiftSkyRendering
import SwiftUI

#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Draws the pause HUD's pictures (033 FR-006, FR-007, FR-009): white on a dark plate, so they read over
/// any background. Here because the wording and the system font are the platform layer's.
enum PauseHUDBitmaps {
    /// Pixels per point of every picture; denser than any display needs, and mipmapped below.
    private static let scale = 3.0

    /// - Parameter dynamicTypeSize: the text size the word follows on iOS, or `nil` for the app's
    ///   current one. macOS has no app-wide Dynamic Type (033 research R8).
    @MainActor
    static func images(dynamicTypeSize: DynamicTypeSize? = nil) -> PauseHUDImages {
        let line = line(UserFacingText.pausePaused, font: font(.title2, dynamicTypeSize: dynamicTypeSize))
        var ascent = CGFloat.zero, descent = CGFloat.zero
        let textWidth = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
        let wordSize = CGSize(width: ceil(textWidth) + 32, height: ceil(ascent + descent) + 16)

        let side = PauseHUDPlacement.buttonSide
        let buttonSize = CGSize(width: side, height: side)

        return PauseHUDImages(
            word: plate(wordSize) { context in
                context.textPosition = CGPoint(x: 16, y: 8 + descent)
                CTLineDraw(line, context)
            },
            pause: plate(buttonSize) { context in
                context.fill([
                    CGRect(x: side * 0.32, y: side * 0.28, width: side * 0.12, height: side * 0.44),
                    CGRect(x: side * 0.56, y: side * 0.28, width: side * 0.12, height: side * 0.44),
                ])
            },
            resume: plate(buttonSize) { context in
                context.move(to: CGPoint(x: side * 0.36, y: side * 0.27))
                context.addLine(to: CGPoint(x: side * 0.74, y: side * 0.5))
                context.addLine(to: CGPoint(x: side * 0.36, y: side * 0.73))
                context.fillPath()
            },
            map: plate(buttonSize) { foldedMap(in: $0, side: side) },
            boostReady: plate(buttonSize) { chevrons(in: $0, side: side) },
            boostOn: plate(buttonSize) { context in
                // Inverted: dark marks on a white plate.
                context.addPath(CGPath(
                    roundedRect: CGRect(origin: .zero, size: buttonSize).insetBy(dx: 3, dy: 3),
                    cornerWidth: 8, cornerHeight: 8, transform: nil
                ))
                context.fillPath()
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                chevrons(in: context, side: side)
            },
            boostDepleted: plate(buttonSize) { context in
                // Struck through.
                chevrons(in: context, side: side)
                for (gray, width) in [(0.0, 7.0), (1.0, 3.0)] {
                    context.setStrokeColor(CGColor(gray: gray, alpha: 1))
                    context.setLineWidth(width)
                    context.move(to: CGPoint(x: side * 0.2, y: side * 0.2))
                    context.addLine(to: CGPoint(x: side * 0.8, y: side * 0.8))
                    context.strokePath()
                }
            },
            wordSize: wordSize
        )
    }

    /// A map folded in three, each panel slanting against its neighbour (SKY-56).
    private static func foldedMap(in context: CGContext, side: Double) {
        for (left, lift, drop) in [(0.21, 0.0, 0.08), (0.42, 0.08, 0.0), (0.63, 0.0, 0.08)] {
            let points = [(0.0, 0.25 + lift), (0.16, 0.25 + drop), (0.16, 0.67 + drop), (0.0, 0.67 + lift)]
            context.addLines(between: points.map { CGPoint(x: side * (left + $0.0), y: side * $0.1) })
            context.closePath()
        }
        context.fillPath()
    }

    /// Two filled chevrons pointing up, for boost (SKY-126).
    private static func chevrons(in context: CGContext, side: Double) {
        for base in [0.24, 0.48] {
            let points = [(0.28, 0.0), (0.5, 0.18), (0.72, 0.0), (0.72, 0.11), (0.5, 0.29), (0.28, 0.11)]
            context.addLines(between: points.map { CGPoint(x: side * $0.0, y: side * (base + $0.1)) })
            context.closePath()
        }
        context.fillPath()
    }

    /// The jump fuel plate (SKY-116): `lines`, top to bottom, on one plate.
    @MainActor
    static func jumpPlate(lines: [String], dynamicTypeSize: DynamicTypeSize? = nil) -> JumpHUDImage {
        let font = font(.body, dynamicTypeSize: dynamicTypeSize)
        let descent = CTFontGetDescent(font)
        let lineHeight = ceil(CTFontGetAscent(font) + descent + 4)
        let lines = lines.map { line($0, font: font) }
        let width = lines.map { CTLineGetTypographicBounds($0, nil, nil, nil) }.max() ?? 0
        let size = CGSize(width: ceil(width) + 24, height: lineHeight * Double(lines.count) + 12)
        let image = plate(size) { context in
            for (index, line) in lines.reversed().enumerated() {
                context.textPosition = CGPoint(x: 12, y: 8 + descent + lineHeight * Double(index))
                CTLineDraw(line, context)
            }
        }
        return JumpHUDImage(image: image, size: size)
    }

    #if os(macOS)
    private typealias TextStyle = NSFont.TextStyle
    #else
    private typealias TextStyle = UIFont.TextStyle
    #endif

    @MainActor
    private static func font(_ style: TextStyle, dynamicTypeSize: DynamicTypeSize?) -> CTFont {
        #if os(macOS)
        return NSFont.preferredFont(forTextStyle: style) as CTFont
        #else
        let traits = dynamicTypeSize.map {
            UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory($0))
        }
        return UIFont.preferredFont(forTextStyle: style, compatibleWith: traits) as CTFont
        #endif
    }

    private static func line(_ text: String, font: CTFont) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(
            string: text,
            attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1),
            ]
        ))
    }

    /// A dark rounded plate of `size` points with `draw`'s white marks on it, in point coordinates from
    /// the bottom-left corner.
    private static func plate(_ size: CGSize, draw: (CGContext) -> Void) -> CGImage {
        // A small sRGB bitmap of positive size: neither call can fail short of running out of memory.
        let context = CGContext(
            data: nil,
            width: Int(size.width * scale),
            height: Int(size.height * scale),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.scaleBy(x: scale, y: scale)
        // Blending is linear, so a lighter plate over the star leaves white text under 4.5:1 contrast.
        context.setFillColor(CGColor(gray: 0, alpha: 0.8))
        context.addPath(CGPath(
            roundedRect: CGRect(origin: .zero, size: size), cornerWidth: 10, cornerHeight: 10, transform: nil
        ))
        context.fillPath()
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        draw(context)
        return context.makeImage()!
    }
}
