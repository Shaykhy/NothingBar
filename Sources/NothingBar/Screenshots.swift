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

        // All images share the tallest panel's height (shorter panels are padded with
        // transparent space below), so they line up when shown side by side.
        let canvasHeight = shots.map { panelSize(for: $0).height }.max() ?? 0

        for shot in shots {
            let appearance = NSAppearance(named: shot.appearance)!
            let host = NSHostingView(rootView: panel(for: shot)
                .frame(height: canvasHeight, alignment: .top))
            host.appearance = appearance
            let size = NSSize(width: host.fittingSize.width, height: canvasHeight)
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
            do {
                guard let png = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
                try png.write(to: url)
                print("wrote \(url.path) (\(rep.pixelsWide)x\(rep.pixelsHigh))")
            } catch {
                FileHandle.standardError.write(Data("error: couldn't write \(url.path): \(error)\n".utf8))
                exit(1)
            }
        }
    }

    /// The panel as it appears in screenshots: real PanelView, sample data, rounded card, transparent margin.
    private static func panel(for shot: Shot) -> some View {
        let model = EarModel(demo: true)
        shot.configure(model)
        return PanelView()
            .environmentObject(model)
            .background(Color(nsColor: .windowBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
            .padding(24)
    }

    private static func panelSize(for shot: Shot) -> NSSize {
        let host = NSHostingView(rootView: panel(for: shot))
        host.appearance = NSAppearance(named: shot.appearance)
        return host.fittingSize
    }
}

/// Borderless windows can't normally become key; allowing it makes controls draw as active.
private final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
