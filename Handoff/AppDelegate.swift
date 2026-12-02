import AppKit
import ShelfModel

final class AppDelegate: NSObject, NSApplicationDelegate {
    let shelf: Shelf
    private lazy var panel = ShelfPanel(shelf: shelf)
    private var isCapturing = false

    override init() {
        // Caches, never the Desktop or the user's screenshot folder.
        let folder = URL.cachesDirectory
            .appending(path: Bundle.main.bundleIdentifier ?? "Handoff")
            .appending(path: "Shots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        shelf = Shelf(folder: folder)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Hotkey.register { [weak self] in self?.startCapture() }
    }

    func startCapture() {
        guard !isCapturing else { return }
        isCapturing = true
        let url = shelf.nextShotURL()
        Task {
            await captureInteractively(to: url)
            isCapturing = false
            // Esc during capture writes no file, and then the model is not touched.
            guard FileManager.default.fileExists(atPath: url.path) else { return }
            panel.place(on: NSEvent.mouseLocation)
            shelf.add(url)
        }
    }
}
