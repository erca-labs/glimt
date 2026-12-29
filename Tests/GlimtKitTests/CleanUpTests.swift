import XCTest
@testable import GlimtKit

@MainActor
final class CleanUpTests: XCTestCase {
    private let day: TimeInterval = 86400
    var box: Sandbox!
    private var trash: URL { box.root.appendingPathComponent("Trash") }
    private var questions: [String] = []

    override func setUp() async throws {
        box = try Sandbox()
        try box.settings.turnOn()
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
    }
    override func tearDown() async throws { box.cleanUp() }

    private func model(answer: Bool = true) -> AppModel {
        let model = box.model(), trash = trash
        model.toTrash = { url in
            let place = trash.appendingPathComponent(url.lastPathComponent)
            try FileManager.default.moveItem(at: url, to: place)
            return place
        }
        model.ask = { [unowned self] title, detail, _ in questions.append(title + " " + detail); return answer }
        return model
    }
    private func names(_ folder: URL) throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() }
    private func chosen(_ months: Int, in folder: URL? = nil) -> CleanUp {
        CleanUp(months: months, folder: (folder ?? box.folder).standardizedFileURL.path, since: Date())
    }

    func testWhatIsOld() throws {
        let now = Date(), since = now - 100 * day
        for (name, age) in [("New.png", 1.0), ("Nearly.png", 85), ("Old.png", 95), ("Old.mov", 95), ("Older.png", 400)] {
            try box.capture(name, age: age * day)
        }
        let shots = try Shot.list(in: box.folder, onlyCaptures: false)
        func due(_ rule: CleanUp, added: Date?) -> [String] { rule.due(shots, now: now, added: { _ in added }).map(\.url.lastPathComponent).sorted() }
        let rule = CleanUp(months: 3, since: since)
        XCTAssertEqual(due(CleanUp(), added: nil), [], "Never, from the start")
        XCTAssertEqual(due(rule, added: nil), ["Old.mov", "Old.png", "Older.png"])
        XCTAssertEqual(due(rule, added: since - day), ["Old.mov", "Old.png", "Older.png"])
        XCTAssertEqual(due(CleanUp(months: 3, onlyRecordings: true, since: since), added: nil), ["Old.mov"])
        XCTAssertEqual(due(CleanUp(months: 12, since: since), added: nil), ["Older.png"])
        XCTAssertEqual(due(rule, added: now - day), [], "Moved here yesterday, so it stays for three months")
        XCTAssertEqual(due(rule, added: since + day), ["Old.mov", "Old.png", "Older.png"], "Moved here more than three months ago")
    }

    func testUnknownAgeIsNotOld() throws {
        let url = try box.capture("Unknown.png")
        try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSince1970: 0)], ofItemAtPath: url.path)
        XCTAssertEqual(CleanUp(months: 1).due(try Shot.list(in: box.folder, onlyCaptures: false), added: { _ in nil }), [])
    }

    func testSpace() throws {
        try box.capture("A.png", text: "A")
        try Data(repeating: 7, count: 3_000_000).write(to: box.folder.appendingPathComponent("B.mov"))
        let shots = try Shot.list(in: box.folder, onlyCaptures: false)
        XCTAssertGreaterThanOrEqual(shots.bytes, 3_000_000)
        XCTAssertLessThan(shots.bytes, 3_300_000)
        XCTAssertEqual(shots.summary, "1 screenshot and 1 recording")
        XCTAssertEqual([Shot]().summary, "0 screenshots")
    }

    func testNothingChangesWithoutAYes() async throws {
        try box.capture("Old.png", age: 200 * day)
        try box.capture("New.png", age: day)
        let model = model(answer: false)
        await until("loading") { model.library.shots.count == 2 }
        model.choose(CleanUp(months: 3))
        XCTAssertEqual(model.cleanUp.months, 3, "Shown while it is asked about")
        await until("the question") { !self.questions.isEmpty && model.cleanUp.months == nil }
        XCTAssertTrue(questions[0].hasPrefix("Move 1 screenshot to the Trash? "), questions[0])
        XCTAssertNil(box.settings.cleanUp.months)
        model.windowClosed()
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(try names(box.folder), ["New.png", "Old.png"])
    }

    func testYesMovesThemAndUndoPutsAllBackForGood() async throws {
        for at in 0..<3 { try box.capture("Old \(at).png", age: (200 + Double(at)) * day) }
        try box.capture("New.png", age: day)
        let model = model()
        await until("loading") { model.library.shots.count == 4 }
        model.choose(CleanUp(months: 3))
        await until("them to go") { model.library.shots.count == 1 && !model.trashed.isEmpty }
        XCTAssertEqual(try names(trash).count, 3)
        XCTAssertEqual(ScreenshotSettings(system: box.system, own: box.own, ownFolder: box.folder).cleanUp, box.settings.cleanUp, "The choice is remembered")

        model.undoTrash()
        await until("all to come back") { model.library.shots.count == 4 }
        XCTAssertTrue(model.trashed.isEmpty)
        model.windowClosed()
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(try names(box.folder).count, 4, "What was put back isn't taken again")
        XCTAssertEqual(questions.count, 1)
    }

    func testOldOnesGoByThemselvesButNotWhileTheyAreLookedAt() async throws {
        try box.capture("Old.png", age: 200 * day)
        try box.capture("New.png", age: day)
        try await Task.sleep(for: .milliseconds(50))
        let model = model()
        model.windowOpened()
        await until("loading") { model.library.shots.count == 2 }
        box.settings.cleanUp = chosen(3)
        try box.capture("Newest.png")
        await until("the newest") { model.library.shots.count == 3 }
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(try names(trash), [])
        model.windowClosed()
        await until("the old one to go") { model.library.shots.count == 2 }
        XCTAssertEqual(try names(trash), ["Old.png"])
        XCTAssertTrue(model.trashed.isEmpty, "⌘Z is for what the owner just did")
        XCTAssertEqual(questions, [])
    }

    func testMovedFromTheDesktopStays() async throws {
        let desktop = box.root.appendingPathComponent("Desktop")
        try box.capture("Old.png", in: desktop, age: 200 * day)
        let model = model()
        await until("loading") { model.library.hasLoaded }
        box.settings.cleanUp = chosen(3)
        try await Task.sleep(for: .milliseconds(50))
        model.move(try Shot.list(in: desktop, onlyCaptures: true), to: box.folder)
        await until("it") { model.library.shots.count == 1 }
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(try names(box.folder), ["Old.png"])
    }

    func testAnotherFolderIsLeftAlone() async throws {
        let other = box.root.appendingPathComponent("Other")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try box.capture("Old.png", in: other, age: 200 * day)
        box.settings.cleanUp = chosen(3)
        let model = model()
        await until("loading") { model.library.hasLoaded }
        XCTAssertEqual(model.cleanUp.months, 3)
        box.system.set(other.path, forKey: "location")
        await until("the other folder") { model.library.shots.count == 1 }
        XCTAssertNil(model.cleanUp.months)
        model.windowClosed()
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(try names(other), ["Old.png"])
    }
}
