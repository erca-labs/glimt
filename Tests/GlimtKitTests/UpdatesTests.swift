import XCTest
@testable import GlimtKit

@MainActor
final class FakeUpdater: Updater {
    var checksAutomatically = true, starts = 0, checks = 0
    func start() { starts += 1 }
    func check() { checks += 1 }
}

@MainActor
final class UpdatesTests: XCTestCase {
    var box: Sandbox!
    override func setUp() async throws { box = try Sandbox() }
    override func tearDown() async throws { box.cleanUp() }

    func testOnlyNewerVersionsAreShown() {
        let updates = Updates(version: "1.9", own: box.own)
        XCTAssertEqual(updates.title, "Check for Updates…")
        for old in ["1.9", "1.8", "0.9.9"] { updates.found(old); XCTAssertNil(updates.newVersion, old) }
        updates.found("1.10")
        XCTAssertEqual(updates.newVersion, "1.10")
        XCTAssertEqual(updates.title, "Update to 1.10…")
        updates.found(nil)
        XCTAssertNil(updates.newVersion)
    }

    func testIsRememberedUntilItIsInstalled() {
        Updates(version: "1.1", own: box.own).found("1.2")
        XCTAssertEqual(Updates(version: "1.1", own: box.own).newVersion, "1.2")
        XCTAssertNil(Updates(version: "1.2", own: box.own).newVersion)
        XCTAssertNil(Updates(version: "1.1", own: box.own).newVersion, "Forgotten once it was installed")
    }

    func testStartsOnceAndNotByItself() {
        let updates = Updates(version: "1.1", own: box.own), updater = FakeUpdater()
        updates.updater = updater
        XCTAssertEqual(updater.starts, 0, "Nothing goes online before the owner knows")
        updates.start()
        updates.start()
        updates.check()
        XCTAssertEqual([updater.starts, updater.checks], [1, 1])
        updates.checksAutomatically = false
        XCTAssertFalse(updater.checksAutomatically)
    }

    func testMenu() {
        let updates = Updates(version: "1.1", own: box.own), model = box.model(updates)
        XCTAssertFalse(model.appMenu().items.contains { $0.title.contains("Update") }, "Not without something that can install it")
        let updater = FakeUpdater()
        updates.updater = updater
        XCTAssertTrue(model.appMenu().items.contains { $0.title == "Check for Updates…" })
        updates.found("1.2")
        XCTAssertTrue(model.appMenu().items.contains { $0.title == "Update to 1.2…" })
        model.checkForUpdates()
        XCTAssertEqual(updater.checks, 1)
    }
}
