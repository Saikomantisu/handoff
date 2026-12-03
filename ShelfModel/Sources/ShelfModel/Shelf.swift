import Foundation
import Observation

public struct Shot: Identifiable, Hashable, Sendable {
    public let url: URL
    public let takenAt: Date
    /// Already part of a Drop.
    public internal(set) var isUsed = false
    public var id: URL { url }
}

extension Shot { // an extension, so the struct keeps its memberwise init
    /// Reads a shot back from its file name: `Safari-2026-12-03-at-14.05.09.png`, maybe with `-2` before
    /// the extension, or `<ms>.png` from earlier versions. Nil for any other file.
    init?(file url: URL) {
        guard url.pathExtension == "png" else { return nil }
        let stem = url.deletingPathExtension().lastPathComponent
        if let ms = Int64(stem) {
            takenAt = Date(timeIntervalSince1970: Double(ms) / 1000)
        } else if let match = stem.firstMatch(of: /.-(\d{4}-\d\d-\d\d-at-\d\d\.\d\d\.\d\d)(-\d+)?$/),
                  let date = Self.timeFormat().date(from: String(match.1)) {
            takenAt = date // local time: a time zone change shifts it, which only moves the 24-hour cleanup
        } else {
            return nil
        }
        self.url = url
    }

    /// macOS's screenshot time with hyphens for spaces. Dots, because Finder shows a colon in a name as a slash.
    static func timeFormat() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd-'at'-HH.mm.ss"
        return formatter
    }
}

/// Every rule about which Context Shots exist, which are visible and selected,
/// and whether the Shelf is shown. No UI and no system calls besides its own folder.
@MainActor @Observable
public final class Shelf {
    public static let limit = 10
    public static let maxAge: TimeInterval = 24 * 60 * 60

    /// Every held shot, oldest first.
    public private(set) var shots: [Shot] = []
    public private(set) var isShown = false
    public private(set) var selected: Set<URL> = []
    private var visibleURLs: Set<URL> = []

    private let folder: URL
    private let now: () -> Date

    /// Loads the valid shot files already in `folder` back as used shots.
    public init(folder: URL, now: @escaping () -> Date = Date.init) {
        self.folder = folder
        self.now = now
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        shots = names.compactMap { name in
            var shot = Shot(file: folder.appendingPathComponent(name))
            shot?.isUsed = true
            return shot
        }
        .sorted { ($0.takenAt, $0.url.path.count) < ($1.takenAt, $1.url.path.count) } // "-2" after its twin
        cleanup()
    }

    /// Shots on the Shelf, oldest first.
    public var visible: [Shot] { shots.filter { visibleURLs.contains($0.url) } }

    /// Where the next capture should write, and the name a saved copy gets: `Visual-Studio-Code-2026-12-03-at-14.05.09.png`.
    /// Hyphens, not spaces, so terminal paths need no escaping.
    public func nextShotURL(app: String? = nil) -> URL {
        let words = app?.split { !$0.isLetter && !$0.isNumber } ?? []
        let base = (words.isEmpty ? "Screenshot" : words.joined(separator: "-")) + "-" + Shot.timeFormat().string(from: now())
        var url = folder.appendingPathComponent("\(base).png")
        var twin = 2
        while FileManager.default.fileExists(atPath: url.path) { // two shots in one second: never overwrite
            url = folder.appendingPathComponent("\(base)-\(twin).png")
            twin += 1
        }
        return url
    }

    public func add(_ url: URL) {
        if !isShown { // earlier shots drop out of view (still held for reuse) and out of the selection
            visibleURLs = []
            selected = []
        }
        shots.append(Shot(file: url) ?? Shot(url: url, takenAt: now())) // the time comes from the name, as on relaunch
        visibleURLs.insert(url)
        selected.insert(url)
        isShown = true
        cleanup()
    }

    public func toggleSelection(of url: URL) {
        if selected.remove(url) == nil { selected.insert(url) }
    }

    /// What dragging `url` carries: every selected shot if it is selected, otherwise just that one.
    public func dragContents(from url: URL) -> [Shot] {
        selected.contains(url)
            ? visible.filter { selected.contains($0.url) }
            : shots.filter { $0.url == url }
    }

    /// Hides the Shelf. Never deletes.
    public func dismiss() {
        isShown = false
    }

    /// Shows every held shot again, used ones still marked used.
    public func reopen() {
        cleanup()
        visibleURLs = Set(shots.map(\.url))
        isShown = true
    }

    /// Removes one shot and deletes its file.
    public func remove(_ url: URL) {
        delete(shots.filter { $0.url == url })
    }

    /// Removes the shots on the Shelf and deletes their files. Held shots it isn't showing stay for `reopen()`.
    public func clearAll() {
        delete(visible)
    }

    /// Keeps the newest `limit` shots, none older than `maxAge`, deleting the rest's files.
    /// Forgets shots whose files have gone missing (macOS purges old temporary files).
    public func cleanup() {
        shots.removeAll { !FileManager.default.fileExists(atPath: $0.url.path) }
        let cutoff = now().addingTimeInterval(-Self.maxAge)
        let keep = Set(shots.filter { $0.takenAt > cutoff }.suffix(Self.limit).map(\.url))
        delete(shots.filter { !keep.contains($0.url) })
    }

    private func delete(_ doomed: [Shot]) {
        let urls = Set(doomed.map(\.url))
        for url in urls { try? FileManager.default.removeItem(at: url) }
        shots.removeAll { urls.contains($0.url) }
        visibleURLs.subtract(urls)
        selected.subtract(urls)
    }

    /// The drag session ended; `accepted` is whether the Agent took the Drop.
    public func dragEnded(carrying dropped: [Shot], accepted: Bool) {
        guard accepted else { return }
        let urls = Set(dropped.map(\.url))
        for i in shots.indices where urls.contains(shots[i].url) { shots[i].isUsed = true }
        selected = []
        isShown = false
    }
}
