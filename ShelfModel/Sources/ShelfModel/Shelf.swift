import Foundation
import Observation

public struct Shot: Identifiable, Hashable, Sendable {
    public let url: URL
    public let takenAt: Date
    /// Already part of a Drop.
    public internal(set) var isUsed = false
    public var id: URL { url }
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
            guard name.hasSuffix(".png"), let ms = Int64(name.dropLast(4)) else { return nil }
            return Shot(url: folder.appendingPathComponent(name),
                        takenAt: Date(timeIntervalSince1970: Double(ms) / 1000), isUsed: true)
        }
        .sorted { $0.takenAt < $1.takenAt }
        cleanup()
    }

    /// Shots on the Shelf, oldest first.
    public var visible: [Shot] { shots.filter { visibleURLs.contains($0.url) } }

    /// Where the next capture should write. Timestamp name, no spaces, so terminal paths need no escaping.
    public func nextShotURL() -> URL {
        folder.appendingPathComponent("\(Int64(now().timeIntervalSince1970 * 1000)).png")
    }

    public func add(_ url: URL) {
        if !isShown { // earlier shots drop out of view (still held for reuse) and out of the selection
            visibleURLs = []
            selected = []
        }
        shots.append(Shot(url: url, takenAt: now()))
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

    /// Removes every shot and deletes their files.
    public func clearAll() {
        delete(shots)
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
