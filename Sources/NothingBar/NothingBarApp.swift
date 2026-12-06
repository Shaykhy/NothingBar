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
    var body: some Scene {
        // Only occupy menu bar space while the earbuds are connected, like AirPods.
        MenuBarExtra(isInserted: Binding(get: { model.audioConnected }, set: { _ in })) {
            PanelView().environmentObject(model)
        } label: {
            Image(nsImage: MenuBarIcon.image)
        }
        .menuBarExtraStyle(.window)
    }
}
