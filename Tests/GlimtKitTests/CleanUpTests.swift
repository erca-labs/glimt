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
        XCTAssertEqual(due(rule, added: nil), [], "It may have come yesterday")
        XCTAssertEqual(due(rule, added: since - day), ["Old.mov", "Old.png", "Older.png"])
        XCTAssertEqual(due(CleanUp(months: 3, onlyRecordings: true, since: since), added: since - day), ["Old.mov"])
        XCTAssertEqual(due(CleanUp(months: 12, since: since), added: since - day), ["Older.png"])
        XCTAssertEqual(due(rule, added: now - day), [], "Moved here yesterday, so it stays for three months")
        XCTAssertEqual(due(rule, added: since + day), ["Old.mov", "Old.png", "Older.png"], "Moved here more than three months ago")
    }

    func testUnknownAgeIsNotOld() throws {
        let url = try box.capture("Unknown.png")
        try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSince1970: 0)], ofItemAtPath: url.path)
        XCTAssertEqual(CleanUp(months: 1).due(try Shot.list(in: box.folder, onlyCaptures: false), added: { _ in .distantPast }), [])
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
        model.moveOldToTrash()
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
        model.moveOldToTrash()
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(try names(box.folder).count, 4, "What was put back isn't taken again")
        model.choose(CleanUp(months: 1))
        await until("the other age") { self.box.settings.cleanUp.months == 1 && model.cleanUp == self.box.settings.cleanUp }
        XCTAssertEqual(try names(box.folder).count, 4, "Not when another age is chosen either")
        XCTAssertEqual(questions.count, 1)
    }

    func testUndoInTheMiddlePutsAllBack() async throws {
        for at in 0..<6 { try box.capture("Old \(at).png", age: 200 * day) }
        let model = model(), move = model.toTrash
        model.toTrash = { url in Thread.sleep(forTimeInterval: 0.3); return try move(url) }
        await until("loading") { model.library.shots.count == 6 }
        model.choose(CleanUp(months: 3))
        await until("the first to go") { (try? self.names(self.trash).count) ?? 0 > 0 }
        XCTAssertTrue(model.canUndo)
        model.undoTrash()
        await until("the end") { !model.canUndo }
        XCTAssertEqual(try names(box.folder).count, 6)
        XCTAssertEqual(try names(trash), [])
        XCTAssertNil(box.settings.cleanUp.months, "Or those that weren't moved yet would go later")
        model.moveOldToTrash()
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(try names(box.folder).count, 6)
    }

    func testUndoInTheMiddleIsNotForALaterOne() async throws {
        for at in 0..<6 { try box.capture("Old \(at).png", age: 200 * day) }
        try box.capture("New.png", age: day)
        let model = model(), move = model.toTrash
        model.toTrash = { url in Thread.sleep(forTimeInterval: 0.3); return try move(url) }
        await until("loading") { model.library.shots.count == 7 }
        model.choose(CleanUp(months: 3))
        await until("the first to go") { (try? self.names(self.trash).count) ?? 0 > 0 }
        model.undoTrash()
        model.trash(try XCTUnwrap(model.library.shots.first { $0.url.lastPathComponent == "New.png" }))
        await until("the old ones to be back") { (try? self.names(self.box.folder).count) == 6 && (try? self.names(self.trash)) == ["New.png"] }
        XCTAssertEqual(model.trashed.map(\.count), [1])
    }

    func testUndoCanBeTriedAgain() async throws {
        for at in 0..<2 { try box.capture("Old \(at).png", age: 200 * day) }
        let model = model()
        var problems = 0
        model.onError = { _ in problems += 1 }
        await until("loading") { model.library.shots.count == 2 }
        model.choose(CleanUp(months: 3))
        await until("them to go") { !model.trashed.isEmpty }
        try FileManager.default.removeItem(at: box.folder)
        model.undoTrash()
        XCTAssertEqual(problems, 1)
        XCTAssertEqual(model.trashed.map(\.count), [2])
        try box.settings.createFolder()
        model.undoTrash()
        XCTAssertEqual(try names(box.folder), ["Old 0.png", "Old 1.png"])
        XCTAssertTrue(model.trashed.isEmpty)
        XCTAssertEqual(problems, 1)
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
        model.moveOldToTrash()
        model.windowClosed()
        model.moveOldToTrash()
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(try names(trash), [], "It may just have been copied")
        model.rest = 0
        model.moveOldToTrash()
        await until("the old one to go") { model.library.shots.count == 2 }
        XCTAssertEqual(try names(trash), ["Old.png"])
        XCTAssertTrue(model.trashed.isEmpty, "⌘Z is for what the owner just did")
        XCTAssertEqual(questions, [])
    }

    /// Starts to move six old ones by itself, slowly, and waits until the first has gone.
    private func slowly() async throws -> AppModel {
        for at in 0..<6 { try box.capture("Old \(at).png", age: (200 + Double(at)) * day) }
        try await Task.sleep(for: .milliseconds(50))
        box.settings.cleanUp = chosen(3)
        let model = model(), move = model.toTrash
        model.toTrash = { url in Thread.sleep(forTimeInterval: 0.4); return try move(url) }
        await until("the first to go") { (try? self.names(self.trash).count) ?? 0 > 0 }
        return model
    }

    func testStopsWhenTheWindowOpens() async throws {
        let model = try await slowly()
        model.windowOpened()
        try await Task.sleep(for: .seconds(2.5))
        XCTAssertLessThan(try names(trash).count, 4)
    }

    func testStopsWhenTheWindowWasOpenForAMoment() async throws {
        let model = try await slowly()
        model.windowOpened()
        model.windowClosed()
        try await Task.sleep(for: .seconds(2.5))
        XCTAssertLessThan(try names(trash).count, 4)
    }

    func testChoiceIsForgottenIfTheFolderChanges() async throws {
        let other = box.root.appendingPathComponent("Other")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try box.capture("Another.png", in: other, age: 200 * day)
        let model = try await slowly()
        model.choose(CleanUp(months: 1)) // Waits for the one that is being moved.
        box.system.set(other.path, forKey: "location")
        await until("the other folder") { model.library.shots.map(\.url.lastPathComponent) == ["Another.png"] }
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(box.settings.cleanUp.folder, box.folder.standardizedFileURL.path)
        XCTAssertEqual(try names(other), ["Another.png"])
        XCTAssertNil(model.cleanUp.months)
        XCTAssertFalse(questions.contains { $0.contains("1 screenshot ") }, "Not asked about the other folder")
    }

    func testNoAgeWithoutAQuestionWhileLoading() async throws {
        try box.capture("Old.png", age: 200 * day)
        let model = model()
        model.choose(CleanUp(months: 3))
        await until("loading") { model.library.hasLoaded }
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(box.settings.cleanUp.months != nil, !questions.isEmpty)
        if questions.isEmpty { XCTAssertEqual(try names(box.folder), ["Old.png"]) }
    }

    func testWhatReplacedAnOldOneStays() async throws {
        let old = try box.capture("Same.png", age: 200 * day)
        let model = model()
        await until("loading") { model.library.shots.count == 1 }
        model.ask = { [box] _, _, _ in
            try? FileManager.default.removeItem(at: old)
            _ = try? box?.capture("Same.png", text: "New")
            return true
        }
        model.choose(CleanUp(months: 3))
        await until("the choice") { self.box.settings.cleanUp.months == 3 }
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(try names(box.folder), ["Same.png"])
        XCTAssertEqual(try names(trash), [])
    }

    func testNeverCanBeChosenWithoutTheFolder() async throws {
        box.settings.cleanUp = chosen(3)
        let model = model()
        await until("loading") { model.library.hasLoaded }
        try FileManager.default.removeItem(at: box.folder)
        await until("it to be missed") { model.library.folderIsMissing }
        model.choose(CleanUp())
        await until("never") { self.box.settings.cleanUp.months == nil }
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
        model.moveOldToTrash()
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(try names(other), ["Old.png"])
    }
}
