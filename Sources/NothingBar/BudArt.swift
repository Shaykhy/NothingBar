import SwiftUI
import AppKit

// Illustrations of the Nothing ear (1) and its case, in Resources/Art: the buds are
// transparent PNG cut-outs of a Gemini-generated illustration; the case is SVG artwork,
// also from Gemini.

enum Side { case left, right }

/// Nothing's signature red (the right bud's dot), used as the panel's accent.
let nothingRed = Color(red: 0.84, green: 0.10, blue: 0.13)

private enum Art {
    static func image(_ name: String, _ ext: String = "svg") -> NSImage {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext),
              let img = NSImage(contentsOf: url) else { return NSImage() }
        return img
    }
    static let budLeft = image("bud-left", "png")
    static let budRight = image("bud-right", "png")
    static let chargingCase = image("case")
}

/// One ear (1) bud, as seen from the outside.
struct BudView: View {
    var side: Side
    var dimmed = false       // e.g. when the bud isn't reporting

    var body: some View {
        let img = side == .left ? Art.budLeft : Art.budRight
        Image(nsImage: img)
            .resizable()
            .interpolation(.high)
            .aspectRatio(img.size.height > 0 ? img.size.width / img.size.height : 0.71, contentMode: .fit)
            .opacity(dimmed ? 0.35 : 1)
            .accessibilityLabel(side == .left ? "Left earbud" : "Right earbud")
    }
}

/// The ear (1) charging case.
struct CaseView: View {
    var body: some View {
        Image(nsImage: Art.chargingCase)
            .resizable()
            .aspectRatio(1, contentMode: .fit)
            .accessibilityLabel("Charging case")
    }
}

// MARK: - Menu bar icon

/// The original earbuds glyph in the menu bar's own colour, with the ear (1)'s white and red
/// dots where each stem meets its head. Not a template image (it has colour), so it follows the
/// menu bar's light/dark appearance itself each time it's drawn.
enum MenuBarIcon {
    private static let pointSize: CGFloat = 14
    // Dot centres in the glyph's own coordinates (measured at 15 pt, top-left origin).
    private static let dots: [(CGPoint, Side)] = [(CGPoint(x: 7.8, y: 9.7), .left), (CGPoint(x: 16.1, y: 9.7), .right)]

    static let image: NSImage = {
        let glyph = NSImage(systemSymbolName: "earbuds", accessibilityDescription: nil)!
            .withSymbolConfiguration(.init(pointSize: pointSize, weight: .regular))!
        let img = NSImage(size: glyph.size, flipped: true) { rect in
            let dark = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let ink = dark ? NSColor.white : NSColor.black
            let tinted = glyph.withSymbolConfiguration(.init(paletteColors: [ink])) ?? glyph
            tinted.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)

            let k = pointSize / 15, d: CGFloat = 2.2 * k
            for (c, side) in dots {
                let center = CGPoint(x: c.x * k, y: c.y * k)
                let dotRect = NSRect(x: center.x - d / 2, y: center.y - d / 2, width: d, height: d)
                if dark {
                    // White on a white glyph would vanish: cut a hairline gap around the dot.
                    NSGraphicsContext.current?.compositingOperation = .clear
                    NSBezierPath(ovalIn: dotRect.insetBy(dx: -0.45, dy: -0.45)).fill()
                    NSGraphicsContext.current?.compositingOperation = .sourceOver
                }
                (side == .left ? NSColor(white: 0.97, alpha: 1) : NSColor(nothingRed)).setFill()
                NSBezierPath(ovalIn: dotRect).fill()
            }
            return true
        }
        img.isTemplate = false
        img.accessibilityDescription = "Nothing ear (1)"
        return img
    }()
}
