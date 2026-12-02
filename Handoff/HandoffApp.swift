import SwiftUI

@main
struct HandoffApp: App {
    @NSApplicationDelegateAdaptor private var app: AppDelegate

    var body: some Scene {
        MenuBarExtra("Handoff", image: "MenuBarIcon") {
            Button("Show Shelf") { app.showShelf() }
            Divider()
            Button("Quit Handoff") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}
