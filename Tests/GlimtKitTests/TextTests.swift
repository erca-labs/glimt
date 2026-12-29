import XCTest
@testable import GlimtKit

@MainActor
final class TextTests: XCTestCase {
    var box: Sandbox!
    override func setUp() async throws { box = try Sandbox() }
    override func tearDown() async throws { box.cleanUp() }

    func testReadsRemembersAndForgets() async throws {
        try box.settings.turnOn()
        let url = try box.capture("a.png", text: "Kvitto från återvinningen\nTotal 249 kr")
        let shot = try XCTUnwrap(Shot(url))
        let file = box.root.appendingPathComponent("text.sqlite")
        let index = TextIndex(file: file)
        index.update(with: [shot])
        await until("the text", seconds: 30) { index.remaining == 0 }
        print("READ:", TextIndex.read(url) ?? "nil", "| languages:", TextIndex.languages)
        XCTAssertTrue(index.matches(shot, "kvitto 249"))
        XCTAssertTrue(index.matches(shot, "ÅTERVINN"))
        XCTAssertFalse(index.matches(shot, "kvitto banana"))

        let again = TextIndex(file: file)
        XCTAssertTrue(again.matches(shot, "kvitto"), "Kept between launches")
        again.update(with: [])
        XCTAssertFalse(TextIndex(file: file).matches(shot, "kvitto"), "Forgotten when the screenshot is gone")
    }
}
