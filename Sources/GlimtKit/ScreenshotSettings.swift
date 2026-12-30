import Foundation

/// macOS's own screenshot settings. Remembers what they were, so that they can be put back.
@MainActor
public final class ScreenshotSettings: NSObject, ObservableObject {
    private let system: UserDefaults
    private let own: UserDefaults
    public let ownFolder: URL
    public var onFolderChange: () -> Void = {}
    @Published public private(set) var isOn: Bool
    /// While Glimt is on. macOS saves a screenshot only when its thumbnail has gone, so showing it makes everything later.
    @Published public private(set) var hidesThumbnail: Bool
    @Published public var copiesNew: Bool { didSet { own.set(copiesNew, forKey: "copiesNew") } }
    @Published var cleanUp: CleanUp { didSet { own.set(try? JSONEncoder().encode(cleanUp), forKey: "cleanUp") } }

    private nonisolated static let keys = [("location", "previousLocation"), ("show-thumbnail", "previousShowThumbnail")]

    public init(system: UserDefaults = UserDefaults(suiteName: "com.apple.screencapture")!,
                own: UserDefaults = .standard,
                ownFolder: URL = FileManager.default.homeDirectoryForCurrentUser
                    .appendingPathComponent("Pictures/Screenshots", isDirectory: true)) {
        self.system = system
        self.own = own
        self.ownFolder = ownFolder
        isOn = own.bool(forKey: "isOn")
        hidesThumbnail = own.object(forKey: "hidesThumbnail") as? Bool ?? true
        copiesNew = own.object(forKey: "copiesNew") as? Bool ?? true
        cleanUp = own.data(forKey: "cleanUp").flatMap { try? JSONDecoder().decode(CleanUp.self, from: $0) } ?? CleanUp()
        super.init()
        thumbnailChanged() // It may have been changed while Glimt wasn't running.
        // Also notices when these are changed in macOS's ⇧⌘5 options.
        for (key, _) in Self.keys { system.addObserver(self, forKeyPath: key, context: nil) }
    }

    deinit { for (key, _) in Self.keys { system.removeObserver(self, forKeyPath: key) } }

    public override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                                      change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        DispatchQueue.main.async { [weak self] in
            if keyPath == "location" { self?.onFolderChange() } else { self?.thumbnailChanged() }
        }
    }

    /// The owner's latest choice counts, wherever it was made. When Glimt is off, the setting isn't about Glimt.
    private func thumbnailChanged() {
        guard isOn else { return }
        let isHidden = system.object(forKey: "show-thumbnail") as? Bool == false
        if isHidden != hidesThumbnail { remember(hidesThumbnail: isHidden) }
    }

    private func remember(hidesThumbnail hides: Bool) {
        hidesThumbnail = hides
        own.set(hides, forKey: "hidesThumbnail")
    }

    /// What it was before Glimt is still remembered, and put back by `turnOff`.
    public func setHidesThumbnail(_ hides: Bool) {
        remember(hidesThumbnail: hides)
        if isOn { system.set(!hides, forKey: "show-thumbnail") }
    }

    /// Where macOS saves screenshots now.
    public var folder: URL {
        guard let path = system.string(forKey: "location") else { return ownFolder }
        return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
    }

    public func turnOn() throws {
        guard !isOn else { return }
        try createFolder()
        for (key, saved) in Self.keys { own.set(system.object(forKey: key), forKey: saved) }
        own.set(true, forKey: "isOn")
        system.set(ownFolder.path, forKey: "location")
        system.set(!hidesThumbnail, forKey: "show-thumbnail")
        isOn = true
    }

    public func turnOff() {
        guard isOn else { return }
        for (key, saved) in Self.keys {
            if let old = own.object(forKey: saved) { system.set(old, forKey: key) } else { system.removeObject(forKey: key) }
            own.removeObject(forKey: saved)
        }
        own.set(false, forKey: "isOn")
        isOn = false
    }

    public func createFolder() throws {
        try FileManager.default.createDirectory(at: isOn ? folder : ownFolder, withIntermediateDirectories: true)
    }
}
