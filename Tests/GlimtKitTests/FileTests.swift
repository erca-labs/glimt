import AppKit
import XCTest
@testable import GlimtKit

@MainActor
final class FileTests: XCTestCase {
    var box: Sandbox!
    override func setUp() async throws { box = try Sandbox() }
    override func tearDown() async throws { box.cleanUp() }

    func testTurningOffPutsSettingsBack() throws {
        box.system.set("~/Elsewhere", forKey: "location")
        box.system.set("~/Last", forKey: "location-last")
        try box.settings.turnOn()
        XCTAssertEqual(box.system.string(forKey: "location"), box.folder.path)
        XCTAssertEqual(box.system.string(forKey: "location-last"), box.folder.path)
        XCTAssertNil(box.system.object(forKey: "location-screenshot"))
        XCTAssertNil(box.system.object(forKey: "location-screenrecording"))
        XCTAssertEqual(box.system.object(forKey: "show-thumbnail") as? Bool, false)
        XCTAssertTrue(box.settings.savesInOwnFolder)
        XCTAssertFalse(box.settings.isLocationUnset)
        box.settings.turnOff()
        XCTAssertEqual(box.system.string(forKey: "location"), "~/Elsewhere")
        XCTAssertEqual(box.system.string(forKey: "location-last"), "~/Last")
        XCTAssertNil(box.system.persistentDomain(forName: "x")) // No accidental domain.
        XCTAssertNil(box.system.object(forKey: "show-thumbnail"))
    }

    func testSplitLocationKeysAreMigratedAndRepaired() throws {
        // Simulate Glimt 1.2.1 on macOS 27: split target keys exist, legacy location is set, split location keys are missing.
        box.own.set(true, forKey: "isOn")
        box.own.set(true, forKey: "hasSavedPreviousLocationLast")
        box.own.set("~/Before", forKey: "previousLocation")
        box.system.set("file", forKey: "target-screenshot")
        box.system.set("file", forKey: "target-screenrecording")
        box.system.set(box.folder.path, forKey: "location")
        box.system.set(box.folder.path, forKey: "location-last")

        var applied = 0
        let settings = ScreenshotSettings(system: box.system, own: box.own, ownFolder: box.folder, isMacOS27OrNewer: true) { applied += 1 }
        XCTAssertEqual(applied, 1)
        XCTAssertEqual(box.system.string(forKey: "location-screenshot"), box.folder.path)
        XCTAssertEqual(box.system.string(forKey: "location-screenrecording"), box.folder.path)
        XCTAssertTrue(settings.savesInOwnFolder)

        box.system.removeObject(forKey: "location-screenshot")
        XCTAssertTrue(settings.isLocationUnset)
        XCTAssertFalse(settings.savesInOwnFolder)

        try settings.useOwnFolder()
        XCTAssertEqual(applied, 2)
        XCTAssertEqual(box.system.string(forKey: "location-screenshot"), box.folder.path)
        XCTAssertEqual(box.system.string(forKey: "location-screenrecording"), box.folder.path)
        XCTAssertTrue(settings.savesInOwnFolder)

        settings.turnOff()
        XCTAssertEqual(box.system.string(forKey: "location"), "~/Before")
        XCTAssertNil(box.system.object(forKey: "location-screenshot"))
        XCTAssertNil(box.system.object(forKey: "location-screenrecording"))

        // Pre-existing split location keys are backed up and restored on turnOn/turnOff.
        box.system.set("~/ShotElsewhere", forKey: "location-screenshot")
        box.system.set("~/RecElsewhere", forKey: "location-screenrecording")
        try settings.turnOn()
        XCTAssertEqual(box.system.string(forKey: "location-screenshot"), box.folder.path)
        XCTAssertEqual(box.system.string(forKey: "location-screenrecording"), box.folder.path)
        settings.turnOff()
        XCTAssertEqual(box.system.string(forKey: "location-screenshot"), "~/ShotElsewhere")
        XCTAssertEqual(box.system.string(forKey: "location-screenrecording"), "~/RecElsewhere")
    }

    func testSplitMigrationPreservesUserChoicesAndPreviousLocation() throws {
        // User picked a custom screenshot folder in ⇧⌘5 and worked around recordings by pointing at ownFolder.
        box.own.set(true, forKey: "isOn")
        box.own.set(true, forKey: "hasSavedPreviousLocationLast")
        box.own.set("~/Before", forKey: "previousLocation")
        box.system.set("file", forKey: "target-screenshot")
        box.system.set("file", forKey: "target-screenrecording")
        box.system.set(box.folder.path, forKey: "location")
        box.system.set("~/Work", forKey: "location-screenshot")
        box.system.set(box.folder.path, forKey: "location-screenrecording")

        var applied = 0
        let migrated = ScreenshotSettings(system: box.system, own: box.own, ownFolder: box.folder, isMacOS27OrNewer: true) { applied += 1 }
        XCTAssertEqual(applied, 1)
        XCTAssertEqual(box.system.string(forKey: "location-screenshot"), "~/Work", "Do not overwrite user-selected split location")
        XCTAssertEqual(box.system.string(forKey: "location-last"), box.folder.path)
        XCTAssertFalse(migrated.savesInOwnFolder)

        migrated.turnOff()
        XCTAssertEqual(box.system.string(forKey: "location"), "~/Before")
        XCTAssertEqual(box.system.string(forKey: "location-screenshot"), "~/Work")
        XCTAssertEqual(box.system.string(forKey: "location-screenrecording"), "~/Before", "Use previousLocation instead of backing up ownFolder")
    }

    func testSettingsAreAppliedAndCanRepairLocation() throws {
        var applied = 0
        let settings = ScreenshotSettings(system: box.system, own: box.own, ownFolder: box.folder, isMacOS27OrNewer: false) { applied += 1 }
        try settings.turnOn()
        XCTAssertEqual(applied, 1)
        XCTAssertTrue(settings.savesInOwnFolder)

        box.system.removeObject(forKey: "location")
        XCTAssertTrue(settings.isLocationUnset)
        XCTAssertFalse(settings.savesInOwnFolder)

        try settings.useOwnFolder()
        XCTAssertEqual(applied, 2)
        XCTAssertEqual(box.system.string(forKey: "location"), box.folder.path)
        XCTAssertEqual(box.system.string(forKey: "location-last"), box.folder.path)
        XCTAssertTrue(settings.savesInOwnFolder)
        XCTAssertFalse(settings.isLocationUnset)

        settings.setHidesThumbnail(false)
        XCTAssertEqual(applied, 3)

        settings.turnOff()
        XCTAssertEqual(applied, 4)
        XCTAssertNil(box.system.object(forKey: "location"))
        XCTAssertNil(box.system.object(forKey: "location-last"))
    }

    func testLegacyEnabledInstallPreservesLocationLast() throws {
        // Simulate upgrading from an older version where isOn was true without backing up location-last.
        box.own.set(true, forKey: "isOn")
        box.own.set("~/Before", forKey: "previousLocation")
        box.system.set("~/LegacyLast", forKey: "location-last")

        var applied = 0
        let missingFolder = box.root.appendingPathComponent("NotCreatedYet")
        box.system.set(missingFolder.path, forKey: "location")
        let missingCheck = ScreenshotSettings(system: box.system, own: box.own, ownFolder: missingFolder, isMacOS27OrNewer: false) { applied += 1 }
        XCTAssertTrue(missingCheck.savesInOwnFolder, "Directory URL hints should not break path equality")
        XCTAssertEqual(applied, 1, "One-time migration applies when location already matches ownFolder")
        XCTAssertEqual(box.system.string(forKey: "location-last"), missingFolder.path)
        let secondLaunch = ScreenshotSettings(system: box.system, own: box.own, ownFolder: missingFolder, isMacOS27OrNewer: false) { applied += 1 }
        XCTAssertTrue(secondLaunch.isOn)
        XCTAssertEqual(applied, 1, "Migration only runs once")
        try secondLaunch.useOwnFolder()
        XCTAssertEqual(applied, 2)
        secondLaunch.turnOff()
        XCTAssertEqual(box.system.string(forKey: "location"), "~/Before")
        XCTAssertEqual(box.system.string(forKey: "location-last"), "~/LegacyLast")

        // A freshly enabled install where location-last was originally unset still removes it on turnOff after restart.
        box.system.removeObject(forKey: "location-last")
        try secondLaunch.turnOn()
        XCTAssertEqual(box.system.string(forKey: "location-last"), missingFolder.path)
        let restarted = ScreenshotSettings(system: box.system, own: box.own, ownFolder: missingFolder, isMacOS27OrNewer: false)
        restarted.turnOff()
        XCTAssertNil(box.system.object(forKey: "location-last"))
    }

    func testThumbnailCanBeShown() async throws {
        box.system.set(false, forKey: "show-thumbnail")
        try box.settings.turnOn()
        XCTAssertTrue(box.settings.hidesThumbnail)
        box.settings.setHidesThumbnail(false)
        XCTAssertEqual(box.system.object(forKey: "show-thumbnail") as? Bool, true)
        box.settings.turnOff()
        XCTAssertEqual(box.system.object(forKey: "show-thumbnail") as? Bool, false, "As it was before Glimt")
        try? await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(box.settings.hidesThumbnail, "Putting it back isn't a new choice")
        let again = ScreenshotSettings(system: box.system, own: box.own, ownFolder: box.folder)
        XCTAssertFalse(again.hidesThumbnail)
        try again.turnOn()
        XCTAssertEqual(box.system.object(forKey: "show-thumbnail") as? Bool, true, "The choice is remembered")
        again.turnOff()
    }

    func testThumbnailChangedInMacOSIsNoticed() async throws {
        try box.settings.turnOn()
        box.system.set(true, forKey: "show-thumbnail")
        await until("the change") { !self.box.settings.hidesThumbnail }
        box.system.removeObject(forKey: "show-thumbnail")
        XCTAssertFalse(ScreenshotSettings(system: box.system, own: box.own, ownFolder: box.folder).hidesThumbnail, "macOS shows it if nothing is set")
    }

    func testNewScreenshotIsOnlyCopiedIfWanted() async throws {
        try box.settings.turnOn()
        XCTAssertTrue(box.settings.copiesNew)
        box.settings.copiesNew = false
        XCTAssertFalse(ScreenshotSettings(system: box.system, own: box.own, ownFolder: box.folder).copiesNew, "The choice is remembered")
        box.board.clearContents()
        box.board.setString("Mine", forType: .string)
        let model = box.model()
        var captured = 0
        model.onCapture = { _ in captured += 1 }
        await until("loading") { model.library.hasLoaded }
        try box.capture("New.png")
        await until("the capture") { captured == 1 }
        XCTAssertEqual(box.board.string(forType: .string), "Mine")
        XCTAssertEqual(model.library.shots.count, 1, "It is still kept")
    }

    func testNewScreenshotIsCopiedAndShown() async throws {
        try box.settings.turnOn()
        try box.capture("Old.png", age: 3600)
        let model = box.model()
        var captured: [String] = []
        model.onCapture = { captured.append($0.url.lastPathComponent) }
        await until("the old one") { model.wall.items.count == 1 }
        XCTAssertNil(box.board.data(forType: .png), "Old ones aren't copied")
        let url = try box.capture("New.png", text: "Hello")
        await until("the capture") { captured == ["New.png"] }
        XCTAssertEqual(box.board.data(forType: .png), try Data(contentsOf: url))
        await until("it on top") { model.wall.items.first?.shot.url.lastPathComponent == "New.png" }
    }

    func testOtherFilesAreShownButNotCopied() async throws {
        try box.settings.turnOn()
        let model = box.model()
        var captured = 0
        model.onCapture = { _ in captured += 1 }
        await until("loading") { model.library.hasLoaded }
        try box.capture("Dropped in.png", tagged: false)
        await until("it") { model.library.shots.count == 1 }
        try await Task.sleep(for: .seconds(2.5))
        XCTAssertEqual(captured, 0)
        XCTAssertNil(box.board.data(forType: .png))
    }

    func testRenamingIsNotANewScreenshot() async throws {
        try box.settings.turnOn()
        let model = box.model()
        var captured = 0
        model.onCapture = { _ in captured += 1 }
        await until("loading") { model.library.hasLoaded }
        let url = try box.capture("A.png")
        await until("the capture") { captured == 1 }
        try FileManager.default.moveItem(at: url, to: box.folder.appendingPathComponent("B.png"))
        await until("the new name") { model.library.shots.first?.url.lastPathComponent == "B.png" }
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(captured, 1)
    }

    func testTrashAndUndo() async throws {
        try box.settings.turnOn()
        let url = try box.capture("glimt test \(UUID().uuidString).png")
        let bytes = try Data(contentsOf: url)
        let model = box.model()
        var captured = 0
        model.onCapture = { _ in captured += 1 }
        await until("loading") { model.library.shots.count == 1 }
        model.trash(model.library.shots[0])
        await until("it to go") { model.library.shots.isEmpty }
        XCTAssertTrue(model.showsUndo)
        model.undoTrash()
        await until("it to come back") { model.library.shots.count == 1 }
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        XCTAssertFalse(model.showsUndo)
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(captured, 0, "Coming back isn't a new screenshot")
    }

    func testMissingFolderIsNoticedAndMadeAgain() async throws {
        try box.settings.turnOn()
        let model = box.model()
        await until("loading") { model.library.hasLoaded }
        try FileManager.default.removeItem(at: box.folder)
        await until("it to be missed") { model.library.folderIsMissing }
        model.createFolder()
        await until("it to be back") { !model.library.folderIsMissing }
        try box.capture("After.png")
        await until("a new one in it") { model.library.shots.count == 1 }
    }

    func testMarkUpKeepsTheOriginal() async throws {
        try box.settings.turnOn()
        let url = try box.capture("Shot.png", text: "Before", age: 600)
        let before = try Data(contentsOf: url)
        let model = box.model()
        var opened: URL?, captured = 0
        model.markUp.openFile = { opened = $0 }
        model.onCapture = { _ in captured += 1 }
        await until("loading") { model.library.shots.count == 1 }
        model.edit(model.library.shots[0])
        let copy = try XCTUnwrap(opened)
        XCTAssertNotEqual(copy, url)
        model.markUp.collect()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: box.folder.path).count, 1, "Only looking leaves nothing")

        let changed = try Data(contentsOf: box.capture("changed.png", text: "After", in: box.root))
        try changed.write(to: copy, options: .atomic)
        model.markUp.collect()
        model.markUp.collect()
        await until("the edited one") { model.library.shots.count == 2 }
        XCTAssertEqual(model.library.shots[0].url.lastPathComponent, "Shot (edited).png")
        XCTAssertEqual(try Data(contentsOf: model.library.shots[0].url), changed)
        XCTAssertEqual(try Data(contentsOf: url), before)
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertEqual(captured, 0)
    }

    func testMovingFromDesktopTakesOnlyScreenshotsAndReplacesNothing() async throws {
        try box.settings.turnOn()
        let desktop = box.root.appendingPathComponent("Desktop")
        try box.capture("Same.png", text: "Desktop", in: desktop, age: 60)
        try box.capture("Holiday.png", in: desktop, tagged: false)
        try box.capture("Same.png", text: "Folder", age: 30)
        let model = box.model()
        XCTAssertEqual(model.move(try Shot.list(in: desktop, onlyCaptures: true), to: box.folder), 0)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: desktop.path), ["Holiday.png"])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: box.folder.path).sorted(), ["Same 2.png", "Same.png"])
    }
}
