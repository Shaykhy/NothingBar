import SwiftUI

@main
enum Main {
    static func main() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--render-screenshots") {
            let dir = i + 1 < args.count ? args[i + 1] : "docs/screenshots"
            Screenshots.render(to: URL(fileURLWithPath: dir))
            exit(0)
        }
        NothingBarApp.main()
    }
}

struct NothingBarApp: App {
    @StateObject private var model = EarModel()
    @State private var panelVisible = false
    var body: some Scene {
        // Only occupy menu bar space while the earbuds are connected, like AirPods. But never
        // remove the item while its panel is open: macOS then fails to tear the item down, and
        // when it's re-inserted it stays stuck in the "open" state and ignores clicks. Instead
        // the open panel shows "Not connected", and the item goes once the panel closes.
        MenuBarExtra(isInserted: Binding(get: { model.audioConnected || panelVisible }, set: { _ in })) {
            PanelView().environmentObject(model)
                .background(WindowVisibility(visible: $panelVisible))
        } label: {
            Image(nsImage: MenuBarIcon.image)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Reports whether the window hosting this view is on screen.
struct WindowVisibility: NSViewRepresentable {
    @Binding var visible: Bool
    func makeNSView(context: Context) -> Tracker {
        Tracker { v in DispatchQueue.main.async { if visible != v { visible = v } } }
    }
    func updateNSView(_ v: Tracker, context: Context) {}

    final class Tracker: NSView {
        let report: (Bool) -> Void
        private var observers: [NSObjectProtocol] = []
        init(report: @escaping (Bool) -> Void) { self.report = report; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError() }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver); observers = []
            guard let w = window else { report(false); return }
            let names: [Notification.Name] = [NSWindow.didChangeOcclusionStateNotification, NSWindow.didBecomeKeyNotification,
                                               NSWindow.didResignKeyNotification, NSWindow.willCloseNotification]
            for name in names {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: w, queue: .main) { [weak self, weak w] n in
                    let shown = n.name != NSWindow.willCloseNotification && (w?.isVisible ?? false) && (w?.occlusionState.contains(.visible) ?? false)
                    self?.report(shown)
                })
            }
            report(w.isVisible && w.occlusionState.contains(.visible))
        }
        deinit { observers.forEach(NotificationCenter.default.removeObserver) }
    }
}
