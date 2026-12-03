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

        shelf.dragEnded(carrying: shelf.dragContents(from: url), accepted: true)

        #expect(!shelf.isShown)
    }

    @Test func aRejectedDragChangesNothing() throws {
        let first = try takeShot()
        let second = try takeShot()
        shelf.toggleSelection(of: first)

        shelf.dragEnded(carrying: shelf.dragContents(from: second), accepted: false)

        #expect(shelf.isShown)
        #expect(shelf.visible.map(\.url) == [first, second])
        #expect(shelf.selected == [second])
        #expect(shelf.visible.allSatisfy { !$0.isUsed })
    }

    // MARK: Take a few, drag once

    @Test func shotsTakenInARowAreAllVisibleAndSelected() throws {
        let urls = try [takeShot(), takeShot(), takeShot()]

        #expect(shelf.visible.map(\.url) == urls)
        #expect(shelf.selected == Set(urls))
    }

    @Test func togglingDeselectsThenReselects() throws {
        let url = try takeShot()

        shelf.toggleSelection(of: url)
        #expect(shelf.selected.isEmpty)

        shelf.toggleSelection(of: url)
        #expect(shelf.selected == [url])
    }

    @Test func draggingASelectedShotCarriesEverySelectedShot() throws {
        let a = try takeShot(), b = try takeShot(), c = try takeShot()
        shelf.toggleSelection(of: b)

        #expect(shelf.dragContents(from: c).map(\.url) == [a, c])
    }

    @Test func draggingAnUnselectedShotCarriesOnlyThatShot() throws {
        _ = try takeShot()
        let b = try takeShot()
        shelf.toggleSelection(of: b)

        #expect(shelf.dragContents(from: b).map(\.url) == [b])
    }

    @Test func anAcceptedDropMarksCarriedShotsUsedAndClearsTheSelection() throws {
        let a = try takeShot(), b = try takeShot()
        shelf.toggleSelection(of: b)

        shelf.dragEnded(carrying: shelf.dragContents(from: a), accepted: true)

        #expect(shelf.shots.filter(\.isUsed).map(\.url) == [a])
        #expect(shelf.selected.isEmpty)
    }

    @Test func afterADropTheNextShotAppearsAlone() throws {
        let a = try takeShot()
        shelf.dragEnded(carrying: shelf.dragContents(from: a), accepted: true)

        let b = try takeShot()

        #expect(shelf.visible.map(\.url) == [b])
        #expect(shelf.selected == [b])
    }

    // MARK: Dismiss and reopen

    func filesOnDisk() throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: folder.path))
    }

    @Test func dismissHidesWithoutDeleting() throws {
        let a = try takeShot(), b = try takeShot()

        shelf.dismiss()

        #expect(!shelf.isShown)
        #expect(shelf.shots.map(\.url) == [a, b])
        #expect(try filesOnDisk() == [a.lastPathComponent, b.lastPathComponent])
    }

    @Test func reopenShowsEveryHeldShotWithItsUsedState() throws {
        let a = try takeShot()
        shelf.dragEnded(carrying: shelf.dragContents(from: a), accepted: true)
        let b = try takeShot()
        shelf.dismiss()

        shelf.reopen()

        #expect(shelf.isShown)
        #expect(shelf.visible.map(\.url) == [a, b])
        #expect(shelf.visible.map(\.isUsed) == [true, false])
    }

    @Test func shotsHiddenWhileSelectedAreNotCarriedAfterReopen() throws {
        try takeShot()
        shelf.dismiss()
        let b = try takeShot()

        shelf.reopen()

        #expect(shelf.selected == [b])
        #expect(shelf.dragContents(from: b).map(\.url) == [b])
    }

    @Test func aShotAfterDismissAppearsAlone() throws {
        _ = try takeShot()
        shelf.dismiss()

        let b = try takeShot()

        #expect(shelf.visible.map(\.url) == [b])
    }

    // MARK: Cleanup and restart

    @Test func anEleventhShotEvictsTheOldestAndDeletesItsFile() throws {
        let first = try takeShot()
        for _ in 2...10 { try takeShot() }

        let eleventh = try takeShot()

        #expect(shelf.shots.count == 10)
        #expect(!shelf.shots.map(\.url).contains(first))
        #expect(shelf.shots.last?.url == eleventh)
        #expect(try filesOnDisk().count == 10)
        #expect(try !filesOnDisk().contains(first.lastPathComponent))
    }

    @Test func aShotOlderThanADayIsEvictedAndItsFileDeleted() throws {
        try takeShot()
        clock.now += 24 * 60 * 60

        let new = try takeShot()

        #expect(shelf.shots.map(\.url) == [new])
        #expect(try filesOnDisk() == [new.lastPathComponent])
    }

    @Test func removingOneShotDeletesItAndItsFile() throws {
        let a = try takeShot(), b = try takeShot()

        shelf.remove(a)

        #expect(shelf.shots.map(\.url) == [b])
        #expect(shelf.visible.map(\.url) == [b])
        #expect(shelf.selected == [b])
        #expect(try filesOnDisk() == [b.lastPathComponent])
    }

    @Test func clearAllEmptiesTheShelfAndTheFolder() throws {
        try takeShot()
        try takeShot()

        shelf.clearAll()

        #expect(shelf.shots.isEmpty)
        #expect(shelf.visible.isEmpty)
        #expect(try filesOnDisk().isEmpty)
    }

    @Test func clearAllKeepsHeldShotsTheShelfIsNotShowing() throws {
        let held = try takeShot()
        shelf.dismiss()
        try takeShot()

        shelf.clearAll()

        #expect(shelf.shots.map(\.url) == [held])
        #expect(shelf.visible.isEmpty)
        #expect(try filesOnDisk() == [held.lastPathComponent])
    }

    @Test func clearAllAfterShowShelfRemovesEveryHeldShot() throws {
        try takeShot()
        shelf.dismiss()
        try takeShot()
        shelf.reopen()

        shelf.clearAll()

        #expect(shelf.shots.isEmpty)
        #expect(try filesOnDisk().isEmpty)
    }

    @Test func aShotWhoseFileWentMissingIsForgotten() throws {
        let a = try takeShot(), b = try takeShot()
        try FileManager.default.removeItem(at: a)
        shelf.dismiss()

        shelf.reopen()

        #expect(shelf.visible.map(\.url) == [b])
    }

    @Test func loadingOnLaunchRestoresValidShotsAsUsed() throws {
        let old = try takeShot()
        clock.now += 23 * 60 * 60
        let a = try takeShot(), b = try takeShot()
        try Data().write(to: folder.appendingPathComponent("notes.txt"))
        clock.now += 2 * 60 * 60 // `old` is now more than a day old

        let relaunched = Shelf(folder: folder, now: { [clock] in clock.now })

        #expect(!relaunched.isShown)
        #expect(relaunched.shots.map(\.url) == [a, b])
        #expect(relaunched.shots.allSatisfy { $0.isUsed })
        #expect(try !filesOnDisk().contains(old.lastPathComponent))
        relaunched.reopen()
        #expect(relaunched.visible.map(\.url) == [a, b])
    }

    // MARK: Save a copy

    @Test func aShotIsNamedAfterItsAppAndTimeAndKeepsItsTimeAfterARelaunch() throws {
        let taken = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 14, minute: 5, second: 9))!
        clock.now = taken
        let url = shelf.nextShotURL(app: "Visual Studio Code")
        try Data("png".utf8).write(to: url)
        shelf.add(url)
        clock.now += 60

        let relaunched = Shelf(folder: folder, now: { [clock] in clock.now })

        #expect(url.lastPathComponent == "Visual-Studio-Code-2026-12-03-at-14.05.09.png")
        #expect(shelf.shots.last?.takenAt == taken)
        #expect(relaunched.shots.last?.takenAt == taken)
    }

    @Test func twoShotsInOneSecondNeverShareAFile() throws {
        let first = shelf.nextShotURL(app: "Safari")
        try Data("png".utf8).write(to: first)
        shelf.add(first)
        let second = shelf.nextShotURL(app: "Safari")
        try Data("png".utf8).write(to: second)
        shelf.add(second)

        let relaunched = Shelf(folder: folder, now: { [clock] in clock.now })

        #expect(second.lastPathComponent == first.deletingPathExtension().lastPathComponent + "-2.png")
        #expect(relaunched.shots.map(\.url) == [first, second])
    }

    @Test func aShotWithNoAppIsNamedScreenshot() throws {
        let url = try takeShot()

        #expect(url.lastPathComponent.hasPrefix("Screenshot-"))
    }

    @Test func launchReadsOldNamesAndIgnoresOtherFiles() throws {
        let old = folder.appendingPathComponent("\(Int64(clock.now.timeIntervalSince1970 * 1000)).png")
        for name in ["notes-1.png", "-2026-12-03-at-14.05.09.png", "Safari-2026-12-03-at-14.05.09.jpg", "Safari-later.png"] {
            try Data().write(to: folder.appendingPathComponent(name))
        }
        try Data().write(to: old)

        let relaunched = Shelf(folder: folder, now: { [clock] in clock.now })

        #expect(relaunched.shots.map(\.url) == [old])
    }
}
