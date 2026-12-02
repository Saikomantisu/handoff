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
    /// Every held shot, oldest first.
    public private(set) var shots: [Shot] = []
    public private(set) var isShown = false
    public private(set) var selected: Set<URL> = []
    private var visibleURLs: Set<URL> = []

    private let folder: URL
    private let now: () -> Date

    public init(folder: URL, now: @escaping () -> Date = Date.init) {
        self.folder = folder
        self.now = now
    }

    /// Shots on the Shelf, oldest first.
    public var visible: [Shot] { shots.filter { visibleURLs.contains($0.url) } }

    /// Where the next capture should write. Timestamp name, no spaces, so terminal paths need no escaping.
    public func nextShotURL() -> URL {
        folder.appendingPathComponent("\(Int64(now().timeIntervalSince1970 * 1000)).png")
    }

    public func add(_ url: URL) {
        if !isShown { visibleURLs = [] } // earlier shots drop out of view but stay held for reuse
        shots.append(Shot(url: url, takenAt: now()))
        visibleURLs.insert(url)
        selected.insert(url)
        isShown = true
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
        visibleURLs = Set(shots.map(\.url))
        isShown = true
    }

    /// The drag session ended; `accepted` is whether the Agent took the Drop.
    public func dropEnded(carrying dropped: [Shot], accepted: Bool) {
        guard accepted else { return }
        let urls = Set(dropped.map(\.url))
        for i in shots.indices where urls.contains(shots[i].url) { shots[i].isUsed = true }
        selected = []
        isShown = false
    }
}
