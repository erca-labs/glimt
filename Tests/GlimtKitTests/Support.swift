import AppKit
import XCTest
@testable import GlimtKit

/// A place of its own for each test: folders, settings and clipboard. Nothing of the owner's is touched.
@MainActor
final class Sandbox {
    let root: URL, own: UserDefaults, system: UserDefaults, board: NSPasteboard, settings: ScreenshotSettings
    var folder: URL { settings.ownFolder }
    private let names = (0..<2).map { _ in "glimt.test.\(UUID().uuidString)" }

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("glimt-\(UUID().uuidString)").resolvingSymlinksInPath()
        own = UserDefaults(suiteName: names[0])!
        system = UserDefaults(suiteName: names[1])!
        board = NSPasteboard(name: .init(names[0]))
        settings = ScreenshotSettings(system: system, own: own, ownFolder: root.appendingPathComponent("Pictures/Screenshots"), isMacOS27OrNewer: false)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("Desktop"), withIntermediateDirectories: true)
    }

    func model(_ updates: Updates? = nil) -> AppModel {
        AppModel(settings: settings, updates: updates ?? Updates(version: "1.1", own: own), places: .init(support: root.appendingPathComponent("Support"), desktop: root.appendingPathComponent("Desktop")), board: board)
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: root)
        for name in names { UserDefaults.standard.removePersistentDomain(forName: name) }
        board.releaseGlobally()
    }

    /// Written like macOS does it: under a hidden name, tagged, then renamed.
    @discardableResult
    func capture(_ name: String, text: String = "", size: NSSize = NSSize(width: 800, height: 500), color: NSColor = .white,
                 in place: URL? = nil, age: TimeInterval = 0, tagged: Bool = true) throws -> URL {
        let place = place ?? folder
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        color.setFill()
        NSRect(origin: .zero, size: size).fill()
        let ink: NSColor = color.usingColorSpace(.deviceRGB)!.brightnessComponent > 0.5 ? .black : .white
        (text as NSString).draw(in: NSRect(x: 40, y: 0, width: size.width - 80, height: size.height - 40),
                                withAttributes: [.font: NSFont.systemFont(ofSize: 44), .foregroundColor: ink])
        NSGraphicsContext.restoreGraphicsState()
        let hidden = place.appendingPathComponent("." + name), url = place.appendingPathComponent(name)
        try rep.representation(using: .png, properties: [:])!.write(to: hidden)
        if tagged { Shot.tag(hidden) }
        let date = Date(timeIntervalSinceNow: -age)
        try FileManager.default.setAttributes([.creationDate: date, .modificationDate: date], ofItemAtPath: hidden.path)
        try FileManager.default.moveItem(at: hidden, to: url)
        return url
    }
}

@MainActor
func until(_ what: String, seconds: Double = 8, file: StaticString = #filePath, line: UInt = #line, until done: () -> Bool) async {
    let end = Date(timeIntervalSinceNow: seconds)
    while !done() {
        if Date() > end { return XCTFail("Waited for: \(what)", file: file, line: line) }
        try? await Task.sleep(for: .milliseconds(20))
    }
}

/// Set GLIMT_PICTURES to a folder to look at a window in each state, over something busy, white and black.
/// Only Glimt's own windows are in the pictures, and they are kept off the screen.
@MainActor
func look(at window: NSWindow, _ name: String, over colors: [NSColor] = [.white, .systemPink, .systemOrange, .systemTeal, .systemBlue, .black]) async throws {
    guard let place = ProcessInfo.processInfo.environment["GLIMT_PICTURES"] else { return }
    typealias Capture = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?
    guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImageFromArray") else { return }
    let behind = NSWindow(contentRect: window.frame.insetBy(dx: -24, dy: -24), styleMask: .borderless, backing: .buffered, defer: false)
    behind.isReleasedWhenClosed = false
    let back = NSView(frame: NSRect(origin: .zero, size: behind.frame.size))
    back.wantsLayer = true
    let layer = CAGradientLayer()
    layer.frame = back.bounds
    layer.colors = colors.map(\.cgColor)
    layer.endPoint = CGPoint(x: 0.4, y: 1)
    back.layer?.addSublayer(layer)
    behind.contentView = back
    behind.order(.below, relativeTo: window.windowNumber)
    window.becomeKey() // Only told so. The keyboard stays with the app the owner is in.
    try await Task.sleep(for: .milliseconds(450))
    var ids: [UnsafeRawPointer?] = [window, behind].map { UnsafeRawPointer(bitPattern: UInt($0.windowNumber)) }
    let image = unsafeBitCast(symbol, to: Capture.self)(.null, CFArrayCreate(nil, &ids, 2, nil), 0)?.takeRetainedValue()
    behind.orderOut(nil)
    let png = try XCTUnwrap(image.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) })
    try png.write(to: URL(fileURLWithPath: place).appendingPathComponent(name + ".png"))
}

extension Sandbox {
    /// Something that looks like a screenshot of an app: a bar, a heading, lines of text and cards.
    func capture(_ name: String, drawing kind: Int, size: CGSize, age: TimeInterval) throws {
        let colors: [(NSColor, NSColor, NSColor)] = [
            (.init(red: 0.05, green: 0.08, blue: 0.13, alpha: 1), .systemBlue, .white), (.white, .systemIndigo, .black),
            (.init(red: 0.97, green: 0.94, blue: 0.89, alpha: 1), .systemOrange, .black), (.init(white: 0.1, alpha: 1), .systemGreen, .white),
            (.init(red: 0.93, green: 0.96, blue: 1, alpha: 1), .systemTeal, .black),
        ]
        let (back, accent, ink) = colors[kind % colors.count]
        let image = NSImage(size: size, flipped: true) { all in
            back.setFill(); all.fill()
            ink.withAlphaComponent(0.06).setFill(); NSRect(x: 0, y: 0, width: all.width, height: 34).fill()
            for (at, color) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() { color.setFill(); NSBezierPath(ovalIn: NSRect(x: 14 + at * 18, y: 12, width: 11, height: 11)).fill() }
            ("Project \(kind + 1)" as NSString).draw(at: NSPoint(x: 24, y: 52), withAttributes: [.font: NSFont.systemFont(ofSize: 26, weight: .bold), .foregroundColor: ink])
            var y: CGFloat = 100
            while y < all.height - 20 {
                accent.withAlphaComponent(Int(y / 90) % 2 == 0 ? 0.85 : 0.35).setFill()
                NSBezierPath(roundedRect: NSRect(x: 24, y: y, width: 70, height: 56), xRadius: 10, yRadius: 10).fill()
                ink.withAlphaComponent(0.7).setFill(); NSBezierPath(roundedRect: NSRect(x: 110, y: y + 8, width: all.width * 0.42, height: 10), xRadius: 5, yRadius: 5).fill()
                ink.withAlphaComponent(0.25).setFill(); NSBezierPath(roundedRect: NSRect(x: 110, y: y + 30, width: all.width * 0.6, height: 9), xRadius: 4, yRadius: 4).fill()
                y += 76
            }
            return true
        }
        let url = folder.appendingPathComponent(name)
        try NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: url)
        try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSinceNow: -age)], ofItemAtPath: url.path)
    }
}
