import AppKit
import ShelfModel

final class AppDelegate: NSObject, NSApplicationDelegate {
    let shelf: Shelf
    private let folder: URL
    private lazy var panel = ShelfPanel(shelf: shelf)
    private var isCapturing = false
    private var watcher: DispatchSourceFileSystemObject?
    /// The shot on the clipboard, its modification date when copied, and the pasteboard's change count after the copy.
    private var clipboard: (url: URL, modified: Date?, changeCount: Int)?

    override init() {
        // $TMPDIR, never the Desktop or the user's screenshot folder. Not Caches or Application Support:
        // Preview can't save Markup back to files there.
        let folder = URL.temporaryDirectory
            .appending(path: Bundle.main.bundleIdentifier ?? "Handoff")
            .appending(path: "Shots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.folder = folder
        shelf = Shelf(folder: folder)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Hotkey.register { [weak self] in self?.startCapture() }
        watchFolder()
        registerLoginItemOnFirstLaunch()
        if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
        // After launch finishes, so the menu bar icon is already up behind the alert.
        if systemOwnsAreaShortcut() { Task { explainShortcutSetup() } }
    }

    /// Preview saves by replacing the file, which shows up as a change to the folder.
    private func watchFolder() {
        let fd = open(folder.path, O_EVTONLY)
        guard fd >= 0 else { return NSLog("Handoff: cannot watch \(folder.path)") }
        watcher?.cancel()
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.folderChanged() }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        watcher = source
    }

    private func folderChanged() {
        shelf.cleanup()
        panel.refresh()
        // An edit to the newest shot replaces it on the clipboard; edits to older shots don't,
        // and neither does any edit once the user has copied something else.
        if let newest = shelf.shots.last, let clipboard, clipboard.url == newest.url,
           NSPasteboard.general.changeCount == clipboard.changeCount,
           modificationDate(newest.url) != clipboard.modified {
            copyToClipboard(newest.url)
        }
    }

    private func modificationDate(_ url: URL) -> Date? {
        // Not URL.resourceValues: those are cached on the URL instance the model keeps.
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    func showShelf() {
        panel.showsPermissionNotice = false
        panel.place(on: NSEvent.mouseLocation)
        shelf.reopen()
    }

    func startCapture() {
        // A capture without access would fail silently, so explain instead.
        guard CGPreflightScreenCaptureAccess() else {
            panel.place(on: NSEvent.mouseLocation)
            panel.showsPermissionNotice = true
            return
        }
        guard !isCapturing else { return }
        // macOS purges old temporary files; screencapture can't create the folder itself.
        if !FileManager.default.fileExists(atPath: folder.path) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            watchFolder()
        }
        isCapturing = true
        // The app being shot, for a useful name when saved. A window picked with Space may belong to another.
        let app = NSWorkspace.shared.frontmostApplication.flatMap { $0 == .current ? nil : $0.localizedName }
        let url = shelf.nextShotURL(app: app)
        Task {
            await captureInteractively(to: url)
            isCapturing = false
            // Esc during capture writes no file, and then the model is not touched.
            guard FileManager.default.fileExists(atPath: url.path) else { return }
            panel.place(on: NSEvent.mouseLocation)
            panel.showsPermissionNotice = false
            shelf.add(url)
            copyToClipboard(url)
        }
    }

    /// PNG data on the general pasteboard, the same format ⌃⌘⇧4 produces. Replaces the previous shot.
    private func copyToClipboard(_ url: URL) {
        guard let png = try? Data(contentsOf: url) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
        clipboard = (url, modificationDate(url), NSPasteboard.general.changeCount)
    }
}
