import AppKit
import SwiftUI

/// Renders the real menu bar panel with sample data to PNGs for the README.
/// Run with: scripts/screenshots.sh  (or NothingBar --render-screenshots <dir>)
enum Screenshots {
    struct Shot {
        let file: String
        let appearance: NSAppearance.Name
        let configure: (EarModel) -> Void
    }

    static let shots: [Shot] = [
        Shot(file: "panel-dark.png", appearance: .darkAqua) { m in
            m.noise = .ancHigh; m.eq = .balanced; m.lowLatency = false
        },
        Shot(file: "panel-light.png", appearance: .aqua) { m in
            m.noise = .transparency; m.eq = .moreBass; m.lowLatency = true
            m.left = Battery(level: 46, charging: false); m.right = Battery(level: 51, charging: false)
            m.caseBat = Battery(level: 23, charging: false)
        },
        Shot(file: "panel-charging-dark.png", appearance: .darkAqua) { m in
            m.noise = .off; m.eq = .voice
            m.left = Battery(level: 97, charging: true); m.right = Battery(level: 100, charging: true)
            m.caseBat = Battery(level: 88, charging: true)
        },
    ]

    static func render(to dir: URL) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.activate(ignoringOtherApps: true)   // controls render in their active (tinted) state
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        for shot in shots {
            let model = EarModel(demo: true)
            shot.configure(model)
            let appearance = NSAppearance(named: shot.appearance)!

            let root = PanelView()
                .environmentObject(model)
                .background(Color(nsColor: .windowBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
                .padding(24)   // transparent margin around the panel

            let host = NSHostingView(rootView: root)
            host.appearance = appearance
            let size = host.fittingSize
            host.frame = NSRect(origin: .zero, size: size)

            let window = KeyWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: size.width, height: size.height),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.appearance = appearance
            window.isOpaque = false
            window.backgroundColor = .clear
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))   // let SwiftUI settle

            // Render at 2x for crisp images on Retina displays and GitHub.
            let scale = 2
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                             pixelsWide: Int(size.width) * scale, pixelsHigh: Int(size.height) * scale,
                                             bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                             colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
            rep.size = size
            appearance.performAsCurrentDrawingAppearance {
                host.cacheDisplay(in: host.bounds, to: rep)
            }
            window.orderOut(nil)

            let url = dir.appendingPathComponent(shot.file)
            if let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: url)
                print("wrote \(url.path) (\(rep.pixelsWide)x\(rep.pixelsHigh))")
            }
        }
    }
}

/// Borderless windows can't normally become key; allowing it makes controls draw as active.
private final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
