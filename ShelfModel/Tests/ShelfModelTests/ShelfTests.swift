import Foundation
import Testing
import ShelfModel

final class TestClock {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
}

@MainActor
struct ShelfTests {
    let folder: URL
    let clock = TestClock()
    let shelf: Shelf

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("ShelfTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        shelf = Shelf(folder: folder, now: { [clock] in clock.now })
    }

    /// Simulates a finished capture: the file appears, then the model hears about it.
    @discardableResult
    func takeShot() throws -> URL {
        clock.now += 1
        let url = shelf.nextShotURL()
        try Data("png".utf8).write(to: url)
        shelf.add(url)
        return url
    }

    @Test func addingAShotShowsTheShelfWithThatShot() throws {
        let url = try takeShot()

        #expect(shelf.isShown)
        #expect(shelf.visible.map(\.url) == [url])
    }

    @Test func anAcceptedDropHidesTheShelf() throws {
        let url = try takeShot()

        shelf.dropEnded(carrying: shelf.dragContents(from: url), accepted: true)

        #expect(!shelf.isShown)
    }

    @Test func aDropThatIsNotAcceptedChangesNothing() throws {
        let first = try takeShot()
        let second = try takeShot()
        shelf.toggleSelection(of: first)

        shelf.dropEnded(carrying: shelf.dragContents(from: second), accepted: false)

        #expect(shelf.isShown)
        #expect(shelf.visible.map(\.url) == [first, second])
        #expect(shelf.selected == [second])
        #expect(shelf.visible.allSatisfy { !$0.isUsed })
    }
}
