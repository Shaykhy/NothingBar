import SwiftUI
import AppKit

// Illustrations of the Nothing ear (1) and its case, in Resources/Art: transparent PNG
// cut-outs of Gemini-generated illustrations. The menu bar icon (tray.png, tray@2x.png) is
// the bud art reduced to a monochrome template.

enum Side { case left, right }

/// Nothing's signature red (the right bud's dot), used as the panel's accent.
let nothingRed = Color(red: 0.84, green: 0.10, blue: 0.13)

private enum Art {
    static func image(_ name: String) -> NSImage {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let img = NSImage(contentsOf: url) else { return NSImage() }
        return img
    }
    static let budLeft = image("bud-left")
    static let budRight = image("bud-right")
    static let chargingCase = image("case")
}

private func aspect(_ img: NSImage) -> CGFloat {
    img.size.height > 0 ? img.size.width / img.size.height : 1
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
            .aspectRatio(aspect(img), contentMode: .fit)
            .opacity(dimmed ? 0.35 : 1)
            .accessibilityLabel(side == .left ? "Left earbud" : "Right earbud")
    }
}

/// The ear (1) charging case.
struct CaseView: View {
    var body: some View {
        Image(nsImage: Art.chargingCase)
            .resizable()
            .interpolation(.high)
            .aspectRatio(aspect(Art.chargingCase), contentMode: .fit)
            .accessibilityLabel("Charging case")
    }
}

// MARK: - Menu bar icon

/// The ear (1) buds as a 16 pt monochrome template image, so macOS tints it like its own
/// menu bar icons. Bundle.main.image picks up tray@2x.png on Retina displays.
enum MenuBarIcon {
    static let image: NSImage = {
        let img = Bundle.main.image(forResource: "tray") ?? NSImage(systemSymbolName: "earbuds", accessibilityDescription: nil)!
        img.isTemplate = true
        img.accessibilityDescription = "Nothing ear (1)"
        return img
    }()
}
