import SwiftUI
import XCTest
@testable import GlimtKit

@MainActor
final class WindowTests: XCTestCase {
    var box: Sandbox!
    let icon = NSImage(systemSymbolName: "eye.square.fill", accessibilityDescription: nil)!
    override func setUp() async throws { box = try Sandbox() }
    override func tearDown() async throws { box.cleanUp() }

    /// 5,000 screenshots should open as fast as 50.
    func testManyScreenshots() async throws {
        try box.settings.turnOn()
        let first = try box.capture("0.png", text: "One")
        for at in 1..<5000 {
            let copy = box.folder.appendingPathComponent("\(at).png")
            try FileManager.default.copyItem(at: first, to: copy)
            try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSinceNow: Double(-at) * 7200)], ofItemAtPath: copy.path)
        }
        // GitHub's Macs are sometimes busy with other things, and then all is slow. The fastest of five says what the code takes.
        func fastest<Result>(_ work: () throws -> Result) rethrows -> (Result, Double) {
            var best = Double.infinity, result: Result!
            for _ in 0..<5 {
                let start = Date()
                result = try work()
                best = min(best, Date().timeIntervalSince(start))
            }
            return (result, best)
        }
        let (shots, list) = try fastest { try Shot.list(in: box.folder, onlyCaptures: false) }
        let (sections, group) = fastest { ShotSection.group(shots) }
        XCTAssertEqual(sections.flatMap(\.shots).count, 5000)
        let (wall, place) = fastest { Wall(sections) { _ in Shapes.unknown } }
        XCTAssertEqual(wall.items.count, 5000)
        XCTAssertLessThan(wall.items(from: 3000, screen: 650).count, 60, "Only what is near is drawn")
        let start = Date(), sizes = shots.map(Shapes.read)
        XCTAssertEqual(sizes.last, CGSize(width: 800, height: 500))
        print("MANY: list \(list) s, group \(group) s, place \(place) s, sizes \(Date().timeIntervalSince(start)) s")
        // GitHub's slowest Macs have needed 0.36 and 1.21 s, and quick ones 0.13 and 0.5 s.
        XCTAssertLessThan(place, 0.6)
        XCTAssertLessThan(list + group, 2)
    }

    /// The settings once froze Glimt: SwiftUI and macOS shrank the window by half a point again and again, until macOS gave up.
    /// It then throws an exception, which fails the test or ends it.
    func testWindowsSettleOnASize() async throws {
        final class Resizes: NSObject {
            var count = 0
            @objc func resized() { count += 1 }
        }
        _ = NSApplication.shared
        let updates = Updates(version: "1.1", own: box.own), updater = FakeUpdater()
        updates.updater = updater
        let model = box.model(updates)
        let views: [(String, AnyView)] = [
            ("settings", AnyView(SettingsView(model: model, hotKey: HotKey(defaults: box.own)))),
            ("welcome", AnyView(WelcomeView(model: model, shortcut: "⇧⌘2", icon: icon) {})),
        ]
        for (name, view) in views {
            updates.found(nil)
            let window = GlassWindow(view), resizes = Resizes()
            window.isReleasedWhenClosed = false
            window.center()
            let top = window.frame.maxY
            NotificationCenter.default.addObserver(resizes, selector: #selector(Resizes.resized), name: NSWindow.didResizeNotification, object: window)
            defer { NotificationCenter.default.removeObserver(resizes) }
            func check(_ when: String) async throws {
                try await Task.sleep(for: .milliseconds(400))
                let content = NSHostingController(rootView: view).sizeThatFits(in: CGSize(width: 1000, height: 1000)).height
                let bar = window.frame.height - window.contentLayoutRect.height
                XCTAssertEqual(window.frame.height, content + bar, accuracy: 1.5, "\(name), \(when): as high as its content")
                XCTAssertEqual(window.frame.maxY, top, "\(name), \(when): the title stays where it is")
            }
            window.orderFrontRegardless()
            try await check("opened")
            updates.found("1.2") // The button gets another text while the window is open.
            try await check("with an update")
            window.close()
            window.orderFrontRegardless()
            try await check("opened again")
            let before = window.frame.height
            if name == "settings" {
                try box.settings.turnOn()
                try await check("turned on")
                XCTAssertEqual(window.frame.height, before, accuracy: 1.5, "As high when Glimt is on as when it is off")
                box.settings.turnOff()
            } else {
                try box.settings.turnOn()
                try await check("next step")
                XCTAssertLessThan(window.frame.height, before - 50, "The next step is lower")
            }
            XCTAssertLessThan(resizes.count, 5, name)
            window.close()
        }
    }

    func testPicturesOfEveryState() async throws {
        guard ProcessInfo.processInfo.environment["GLIMT_PICTURES"] != nil else { throw XCTSkip("Only for looking") }
        let updates = Updates(version: "1.1", own: box.own), updater = FakeUpdater()
        updates.updater = updater
        let model = box.model(updates)
        func picture(_ view: some View, _ name: String, dark: Bool = false) async throws {
            let window = GlassWindow(view)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.setFrameOrigin(NSPoint(x: -9000, y: -9000))
            window.orderFrontRegardless()
            try await look(at: window, name)
            window.orderOut(nil)
        }
        func panel(_ name: String, dark: Bool = false) async throws {
            let panel = PanelController(model: model).panel
            panel.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            panel.setFrame(Glass.windowFrame(around: NSRect(x: -9000, y: -9000, width: Wall.width, height: GridView.height(for: model))), display: false)
            panel.orderFrontRegardless()
            try await look(at: panel, name)
            panel.orderOut(nil)
        }
        try await picture(WelcomeView(model: model, shortcut: "⇧⌘2", icon: icon) {}, "welcome")
        try await picture(WelcomeView(model: model, shortcut: "⇧⌘2", icon: icon) {}, "welcome-dark", dark: true)
        try await panel("off", dark: true)
        try await picture(SettingsView(model: model, hotKey: HotKey(defaults: box.own)), "settings-off")
        try box.settings.turnOn()
        await until("loading") { model.library.hasLoaded }
        try await panel("empty")
        try await picture(SettingsView(model: model, hotKey: HotKey(defaults: box.own)), "settings")
        try await picture(SettingsView(model: model, hotKey: HotKey(defaults: box.own)), "settings-dark", dark: true)
        updates.found("1.2")
        try await picture(SettingsView(model: model, hotKey: HotKey(defaults: box.own)), "settings-update")
        for at in 0..<9 { try box.capture("\(at).png", drawing: at, size: CGSize(width: 1200, height: 750), age: Double(at) * 4000) }
        await until("shots") { model.wall.items.count == 9 }
        for at in 0..<3 {
            let recording = box.folder.appendingPathComponent("Screen Recording \(at).mov")
            try Data(count: 48_000_000).write(to: recording)
        }
        await until("recordings") { model.wall.items.count == 12 }
        box.settings.cleanUp = CleanUp(months: 6, folder: box.folder.standardizedFileURL.path)
        try await picture(SettingsView(model: model, hotKey: HotKey(defaults: box.own)), "settings-old")
        try await picture(SettingsView(model: model, hotKey: HotKey(defaults: box.own)), "settings-old-dark", dark: true)
        for at in 0..<3 { try FileManager.default.removeItem(at: box.folder.appendingPathComponent("Screen Recording \(at).mov")) }
        await until("no recordings") { model.wall.items.count == 9 }
        try await panel("update")
        try await panel("update-dark", dark: true)
        try FileManager.default.removeItem(at: box.folder)
        await until("missing") { model.library.folderIsMissing }
        try await panel("missing")
    }
}
