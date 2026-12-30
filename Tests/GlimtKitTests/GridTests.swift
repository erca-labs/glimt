import AppKit
import XCTest
@testable import GlimtKit

@MainActor
final class GridTests: XCTestCase {
    var box: Sandbox!
    override func setUp() async throws { box = try Sandbox() }
    override func tearDown() async throws { box.cleanUp() }

    func testSectionsAndArrows() throws {
        try box.settings.turnOn()
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 12))! // A Thursday.
        for (at, days) in [0, 0, 0, 0, 1, 2, 3, 20, 40].enumerated() {
            let date = now.addingTimeInterval(Double(-days * 86400 - at * 60))
            try box.capture("\(at).png", age: Date().timeIntervalSince(date))
        }
        let sections = ShotSection.group(try Shot.list(in: box.folder, onlyCaptures: false), now: now, calendar: calendar)
        XCTAssertEqual(sections.map(\.title), ["Today", "Yesterday", "This Week", "December 2026", "November 2026"])
        XCTAssertEqual(sections.map(\.shots.count), [4, 1, 2, 1, 1])
    }

    /// The shapes are those of an owner's real screenshots, from tall to very wide.
    static let shapes: [CGSize] = [(471, 654), (487, 543), (521, 599), (804, 233), (702, 627), (569, 555), (494, 436), (756, 491), (856, 336), (817, 463), (1191, 859)]
        .map { CGSize(width: $0.0, height: $0.1) }

    func testRowsReachBothEdgesAndArrows() throws {
        try box.settings.turnOn()
        let now = Calendar.current.startOfDay(for: Date()).addingTimeInterval(12 * 3600)
        for at in Self.shapes.indices { // Four today, five yesterday and two long ago.
            let days = at < 4 ? 0 : at < 9 ? 1 : 60
            try box.capture("\(at).png", age: Date().timeIntervalSince(now.addingTimeInterval(Double(-at * 60 - 130 - days * 86400))))
        }
        func name(_ shot: Shot?) -> String { shot?.url.deletingPathExtension().lastPathComponent ?? "none" }
        let sections = ShotSection.group(try Shot.list(in: box.folder, onlyCaptures: false), now: now)
        let wall = Wall(sections, now: now) { Self.shapes[Int(name($0))!] }
        XCTAssertEqual(wall.headings.prefix(3).map(\.title), ["2 min ago", "Earlier today", "Yesterday"])
        XCTAssertEqual(wall.items.map { name($0.shot) }, Self.shapes.indices.map(String.init))
        XCTAssertEqual(wall.items.map(\.isBig), [true] + Array(repeating: false, count: 10))
        check(wall)

        // 0 is big, 1 and 2 are beside each other, and 3 is as wide as the window.
        func go(_ move: Move, _ from: String?) -> String { name(wall.shot(move, from: wall.items.first { name($0.shot) == from }?.id)) }
        XCTAssertEqual(go(.down, nil), "0")
        XCTAssertEqual(["1", "2"].contains(go(.down, "0")), true)
        XCTAssertEqual(go(.right, "0"), "1")
        XCTAssertEqual(go(.right, "1"), "2")
        XCTAssertEqual(go(.down, "1"), "3")
        XCTAssertEqual(go(.down, "2"), "3")
        XCTAssertEqual(go(.left, "3"), "2")
        XCTAssertEqual(go(.up, "1"), "0")
        XCTAssertEqual(go(.up, "0"), "0")
        XCTAssertEqual(go(.left, "0"), "0")
        XCTAssertEqual(go(.right, "10"), "10")
        XCTAssertEqual(go(.down, "10"), "10")

        let found = Wall([ShotSection(title: "2 screenshots", shots: wall.items[1...2].map(\.shot))], isSearch: true, now: now) { _ in Shapes.unknown }
        XCTAssertEqual(found.headings.map(\.title), ["2 screenshots"])
        XCTAssertEqual(found.items.map(\.isBig), [false, false])
        XCTAssertEqual(found.items[0].frame.height, found.items[0].box.height + Wall.lineHeight)
        XCTAssertEqual(name(wall.neighbour(of: wall.items[10].id)), "9")
    }

    /// Any mix of shapes: no holes, nothing on top of anything, and nothing too small to press.
    func testAnyShapesFillTheRows() throws {
        try box.settings.turnOn()
        for at in 0..<40 { try box.capture("\(at).png", size: NSSize(width: 4, height: 4), age: Double(at) + 5) }
        let shots = try Shot.list(in: box.folder, onlyCaptures: false)
        var random = SystemRandomNumberGenerator()
        for _ in 0..<300 {
            let some = Array(shots.prefix(Int.random(in: 1...40, using: &random)))
            let sizes = Dictionary(uniqueKeysWithValues: some.map { ($0, CGSize(width: Int.random(in: 20...2500, using: &random), height: Int.random(in: 20...2500, using: &random))) })
            check(Wall([ShotSection(title: "Today", shots: some)]) { sizes[$0]! })
        }
    }

    private func check(_ wall: Wall, line: UInt = #line) {
        for row in Dictionary(grouping: wall.items, by: \.frame.minY).values {
            let row = row.sorted { $0.frame.minX < $1.frame.minX }
            XCTAssertEqual(row.first?.frame.minX, Wall.side, line: line)
            XCTAssertEqual(row.last?.frame.maxX, Wall.side + Wall.inner, line: line)
            XCTAssertEqual(Set(row.map(\.frame.height)).count, 1, line: line)
            for (one, next) in zip(row, row.dropFirst()) { XCTAssertEqual(next.frame.minX - one.frame.maxX, Wall.gap, line: line) }
            for item in row { XCTAssertTrue(item.frame.width >= Wall.narrowest && item.box.height >= Wall.lowest, line: line) }
        }
        let tops = Set(wall.items.map(\.frame.minY)).sorted()
        for (top, next) in zip(tops, tops.dropFirst()) {
            XCTAssertLessThan(wall.items.filter { $0.frame.minY == top }.map(\.frame.maxY).max()!, next, line: line)
        }
        XCTAssertLessThan(wall.items.last!.frame.maxY, wall.height, line: line)
    }

    func testBigPictureFillsTheWindow() throws {
        try box.settings.turnOn()
        let shot = try XCTUnwrap(Shot(try box.capture("0.png")))
        func big(_ width: CGFloat, _ height: CGFloat) -> Wall.Item {
            Wall([ShotSection(title: "Today", shots: [shot])]) { _ in CGSize(width: width, height: height) }.items[0]
        }
        for (width, height) in [(1600.0, 1000.0), (900, 800), (900, 400), (471, 654), (500, 3000)] as [(CGFloat, CGFloat)] {
            let item = big(width, height)
            XCTAssertEqual(item.box.width, Wall.inner)
            XCTAssertEqual(item.image.width / item.image.height, width / height, accuracy: 0.01, "Never squeezed")
            XCTAssertGreaterThanOrEqual(item.image.width + 1, Wall.inner)
        }
        XCTAssertEqual(big(500, 3000).box.height, Wall.tallestBig, "An endless one is cut off")
        XCTAssertEqual(big(40, 20).image, CGSize(width: 60, height: 30), "A tiny one isn't blown up")
    }

    /// Only for looking: real shapes, over a dark app and over something bright.
    func testPicturesOfRealShapes() async throws {
        guard ProcessInfo.processInfo.environment["GLIMT_PICTURES"] != nil else { throw XCTSkip("Only for looking") }
        try box.settings.turnOn()
        for (at, shape) in Self.shapes.enumerated() {
            let hours = [0, 0.4, 0.5, 0.6, 220, 221, 222, 260, 360, 1050, 1200][at]
            try box.capture("\(at).png", drawing: at, size: shape, age: hours * 3600 + 5)
        }
        let model = box.model(), panel = PanelController(model: model).panel
        await until("the grid") { model.wall.items.count == Self.shapes.count }
        model.windowOpened()
        for (name, look_, back) in [("light-on-dark", NSAppearance.Name.aqua, [NSColor.black, .black]), ("light-on-color", .aqua, [.systemOrange, .systemPurple, .systemBlue]),
                                    ("dark-on-dark", .darkAqua, [.black, .black])] {
            panel.appearance = NSAppearance(named: look_)
            panel.setFrame(Glass.windowFrame(around: NSRect(x: -9000, y: -9000, width: Wall.width, height: min(model.wall.height, 1000))), display: true)
            panel.orderFrontRegardless()
            try await look(at: panel, name, over: back)
        }
        panel.appearance = NSAppearance(named: .aqua)
        for at in [0, 1, 3, 5, 8] {
            model.choose(model.wall.items[at].id, by: .pointer)
            try await look(at: panel, "time-\(at)", over: [.black, .black])
        }
        panel.orderOut(nil)
    }

    func testSwedishRegionKeepsItsClock() {
        XCTAssertEqual(ShotSection.english(Locale(identifier: "sv_SE")).identifier, "en_SE")
        let formatter = DateFormatter()
        formatter.locale = ShotSection.english(Locale(identifier: "sv_SE"))
        formatter.timeZone = .gmt
        formatter.setLocalizedDateFormatFromTemplate("EEE jmm")
        XCTAssertEqual(formatter.string(from: Date(timeIntervalSince1970: 13 * 3600)), "Thu 13:00")
    }

    func testTimeOnThePicture() throws {
        try box.settings.turnOn()
        let calendar = Calendar.current
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 14))!
        func label(_ month: Int, _ day: Int, year: Int = 2026, underHeading: Bool = true) throws -> [String] {
            let date = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 9, minute: 41))!
            let shot = try XCTUnwrap(Shot(try box.capture("\(UUID()).png", size: NSSize(width: 4, height: 4), age: Date().timeIntervalSince(date))))
            return ShotSection.label(shot, underHeading: underHeading, now: now)
        }
        XCTAssertTrue(try label(12, 28)[0].hasPrefix("9:41") || label(12, 28)[0].hasPrefix("09:41"))
        XCTAssertTrue(try label(12, 28, underHeading: false)[0].hasPrefix("Today "))
        XCTAssertTrue(try label(12, 27, underHeading: false)[0].hasPrefix("Yesterday "))
        XCTAssertTrue(try label(12, 24)[0].hasPrefix("Thu "))
        XCTAssertTrue(try label(12, 19)[0].contains("Dec") && label(12, 19)[0].contains("41"))
        XCTAssertTrue(try label(12, 19, year: 2025)[0].contains("2025"), "Another year says so")
    }

    func testRecordingsAreKnownByName() {
        func known(_ name: String) -> Bool { Shot.isCapture(URL(fileURLWithPath: "/nowhere/" + name)) }
        XCTAssertTrue(known("Skärminspelning 2026-12-28 kl. 11.42.05.mov"))
        XCTAssertTrue(known("Ska\u{308}rminspelning 2026-12-28.mov"), "The way some disks spell ä")
        XCTAssertTrue(known("Screen Recording 2026-12-28 at 11.42.05.mov"))
        XCTAssertFalse(known("Holiday.mov"))
        XCTAssertFalse(known("Skärminspelning.png"))
    }

    /// The frames are what macOS reported for a new icon during its first third of a second.
    func testOpensUnderTheIconAndNeverInTheLeftCorner() {
        let screen = NSRect(x: 0, y: 0, width: 1792, height: 1120), area = NSRect(x: 0, y: 0, width: 1792, height: 1090)
        for early in [NSRect(x: 0, y: 0, width: 38, height: 0), NSRect(x: 0, y: -26, width: 38, height: 30), NSRect(x: 0, y: -30, width: 38, height: 30)] {
            XCTAssertFalse(PanelController.isInMenuBar(early, of: screen))
        }
        let icon = NSRect(x: 1209, y: 1090, width: 38, height: 30)
        XCTAssertTrue(PanelController.isInMenuBar(icon, of: screen))
        XCTAssertEqual(PanelController.frame(under: icon, in: area, height: 650), NSRect(x: 1028, y: 434, width: 400, height: 650))
        XCTAssertEqual(PanelController.frame(under: nil, in: area, height: 650).maxX, 1784)
        XCTAssertEqual(PanelController.frame(under: NSRect(x: 1750, y: 1090, width: 38, height: 30), in: area, height: 650).maxX, 1784)
        XCTAssertEqual(PanelController.frame(under: icon, in: NSRect(x: 0, y: 0, width: 1024, height: 500), height: 650).height, 484, "A small screen")
        let left = NSRect(x: -1920, y: 0, width: 1920, height: 1080)
        XCTAssertTrue(PanelController.isInMenuBar(NSRect(x: -700, y: 1050, width: 38, height: 30), of: left), "A second screen")
    }

    func testShadowsFitTheSmallestScreenshots() {
        for corner: CGFloat in [12, 18] { XCTAssertLessThanOrEqual(SoftShadow.smallest(corner: corner), min(Wall.lowest, Wall.narrowest)) }
    }

    /// As the glass's contentView, only 20 frames a second reach the screen when scrolling.
    func testScreenshotsAreNotInsideTheGlass() throws {
        guard #available(macOS 26, *) else { throw XCTSkip("No Liquid Glass before macOS 26") }
        let content = NSView(), back = Glass.back(content)
        let glass = try XCTUnwrap(back.subviews.first as? NSGlassEffectView)
        XCTAssertFalse(content.isDescendant(of: glass))
        XCTAssertTrue(back.subviews.last === content)
    }

    func testShadowDoesNotCoverTheMenuBar() {
        let area = NSRect(x: 0, y: 0, width: 1792, height: 1090)
        let glass = PanelController.frame(under: nil, in: area, height: 650), window = Glass.windowFrame(around: glass)
        XCTAssertEqual(window.maxY, area.maxY)
        XCTAssertEqual(Glass.glassFrame(in: window), glass)
    }

    func testShortcutText() {
        XCTAssertEqual(Shortcut.standard.text, "⇧⌘2")
        XCTAssertFalse(Shortcut.standard.isUsedByMacOS)
    }

    /// Clicks and keys go through the real window, which is kept off the screen.
    func testClicksKeysAndPictures() async throws {
        try box.settings.turnOn()
        let colors: [NSColor] = [.white, .black, .systemTeal, .systemOrange, .white, .systemIndigo, .systemGreen, .black]
        for (at, color) in colors.enumerated() {
            let size = at == 2 ? NSSize(width: 500, height: 1800) : at == 5 ? NSSize(width: 1600, height: 300) : NSSize(width: 800, height: 500)
            try box.capture("\(at).png", text: ["Invoice 2041", "Error: timeout", "Map of Oslo", "Ticket", "Notes", "Wide", "Green", "Dark"][at],
                            size: size, color: color, age: Double(at) * 40_000 + 5)
        }
        let model = box.model()
        let controller = PanelController(model: model)
        let panel = controller.panel
        panel.setFrameOrigin(NSPoint(x: -9000, y: -9000))
        model.windowOpened()
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        await until("the grid") { model.wall.items.count == 8 && tiles(panel).count > 4 && tiles(panel).allSatisfy { $0.picture != nil } }

        // Pointing and clicking copies, and then the window closes.
        let second = try XCTUnwrap(tiles(panel).first { $0.shot?.url.lastPathComponent == "1.png" })
        model.choose(second.shot?.id, by: .pointer)
        try await picture(of: panel, "pointed")
        model.choose(model.wall.items[0].id, by: .pointer)
        try await picture(of: panel, "pointed-big")
        click(second, count: 1)
        XCTAssertEqual(box.board.data(forType: .png), try Data(contentsOf: box.folder.appendingPathComponent("1.png")))
        XCTAssertEqual(model.copied, second.shot?.id)
        try await picture(of: panel, "copied")
        await until("it to close") { !panel.isVisible }

        // Double-clicking marks up a copy.
        var opened: URL?
        model.markUp.openFile = { opened = $0 }
        model.windowOpened()
        panel.orderFrontRegardless()
        click(second, count: 1)
        click(second, count: 2)
        XCTAssertEqual(opened?.lastPathComponent, "1 (edited).png")
        XCTAssertFalse(panel.isVisible)

        // Keys.
        model.windowOpened()
        panel.orderFrontRegardless()
        XCTAssertTrue(controller.handle(key(125))) // Down
        XCTAssertTrue(controller.handle(key(124))) // Right
        XCTAssertTrue(model.shot(model.chosen)?.url.lastPathComponent == "1.png" && model.chosenBy == .keys)
        try await picture(of: panel, "keyboard")
        XCTAssertTrue(controller.handle(key(36))) // Return
        XCTAssertEqual(model.copied, second.shot?.id)
        XCTAssertTrue(controller.handle(key(53))) // Esc
        XCTAssertFalse(panel.isVisible)

        // Search.
        await until("the text to be read", seconds: 90) { model.index.remaining == 0 }
        model.windowOpened()
        panel.orderFrontRegardless()
        model.query = "invoice"
        XCTAssertEqual(model.wall.items.map(\.shot.url.lastPathComponent), ["0.png"])
        XCTAssertEqual(model.shot(model.chosen)?.url.lastPathComponent, "0.png")
        XCTAssertEqual(model.wall.headings.map(\.title), ["1 screenshot"])
        let line = try XCTUnwrap(model.index.line(in: model.wall.items[0].shot, for: "invoice"))
        XCTAssertEqual(line.runs.filter { $0.inlinePresentationIntent == .stronglyEmphasized }.map { String(line[$0.range].characters) }, ["Invoice"])
        try await picture(of: panel, "search")
        model.query = "zebra"
        try await picture(of: panel, "nothing")
        model.query = ""
        panel.appearance = NSAppearance(named: .darkAqua)
        model.choose(second.shot?.id, by: .pointer)
        try await picture(of: panel, "dark")

        // Down to the last one, which wasn't drawn at first.
        for _ in 0..<12 { XCTAssertTrue(controller.handle(key(125))); try await Task.sleep(for: .milliseconds(30)) }
        let last = try XCTUnwrap(model.chosen)
        await until("the last one to be in view") {
            guard let view = tiles(panel).first(where: { $0.shot?.id == last }) else { return false }
            let frame = view.convert(view.bounds, to: nil)
            return frame.minY >= Glass.room.bottom + Wall.end - 16 && frame.minY < panel.frame.height
        }
        try await picture(of: panel, "end")

        // Moving one to the Trash and back. This uses the real Trash, and leaves nothing in it.
        let gone = try XCTUnwrap(model.shot(last))
        model.trash(gone)
        XCTAssertTrue(model.showsUndo)
        await until("it to go") { model.wall.items.count == 7 }
        try await picture(of: panel, "undo")
        model.undoTrash()
        XCTAssertFalse(model.showsUndo)
        await until("it to come back") { model.wall.items.count == 8 }
    }

    /// Lifting each one that passes under the pointer is what made scrolling uneven.
    func testNothingIsPointedAtWhileScrolling() async throws {
        try box.settings.turnOn()
        for at in 0..<14 { try box.capture("\(at).png", age: Double(at) * 60 + 5) }
        let model = box.model(), panel = PanelController(model: model).panel
        panel.setFrameOrigin(NSPoint(x: -9000, y: -9000))
        model.windowOpened()
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        await until("the grid") { model.wall.items.count == 14 && tiles(panel).count > 4 }
        await until("it to be still") { !MouseView.isScrolling }

        func enter(_ view: MouseView) { MouseView.stillAt = nil; view.mouseEntered(with: NSEvent()) }
        let seen = tiles(panel)
        enter(seen[0])
        XCTAssertEqual(model.chosen, seen[0].shot?.id)
        let clip = try XCTUnwrap(seen[0].enclosingScrollView?.contentView)
        clip.scroll(to: NSPoint(x: 0, y: 60))
        XCTAssertNil(model.chosen, "Put down when scrolling starts")
        enter(seen[1])
        XCTAssertNil(model.chosen, "Not lifted when it passes by")
        await until("the scrolling to end") { !MouseView.isScrolling }
        enter(seen[1])
        XCTAssertEqual(model.chosen, seen[1].shot?.id)
    }

    func testTextIsNotReadWhileLookingAround() async throws {
        try box.settings.turnOn()
        let model = box.model()
        model.windowOpened()
        XCTAssertTrue(model.index.isPaused)
        try box.capture("1.png", text: "Invoice 2041")
        await until("it to wait") { model.index.remaining == 1 }
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(model.index.remaining, 1)
        model.query = "invoice"
        XCTAssertFalse(model.index.isPaused, "A search needs the text")
        await until("it to be found", seconds: 30) { model.wall.items.count == 1 }
        model.query = ""
        XCTAssertTrue(model.index.isPaused)
        model.windowClosed()
        XCTAssertFalse(model.index.isPaused)
    }

    private func tiles(_ panel: NSPanel) -> [MouseView] {
        func all(_ view: NSView) -> [MouseView] { (view as? MouseView).map { [$0] } ?? view.subviews.flatMap(all) }
        return all(panel.contentView!)
    }

    private func click(_ view: NSView, count: Int) {
        let at = view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            view.window!.sendEvent(NSEvent.mouseEvent(with: type, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                     windowNumber: view.window!.windowNumber, context: nil, eventNumber: 0, clickCount: count, pressure: 1)!)
        }
    }

    private func key(_ code: UInt16) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                         characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)!
    }

    private func picture(of panel: NSPanel, _ name: String) async throws { try await look(at: panel, name) }
}
