import Foundation

/// macOS's own screenshot settings. Remembers what they were, so that they can be put back.
@MainActor
public final class ScreenshotSettings: NSObject, ObservableObject {
    private let system: UserDefaults
    private let own: UserDefaults
    private let apply: () -> Void
    public let ownFolder: URL
    public var onFolderChange: () -> Void = {}
    @Published public private(set) var isOn: Bool
    /// While Glimt is on. macOS saves a screenshot only when its thumbnail has gone, so showing it makes everything later.
    @Published public private(set) var hidesThumbnail: Bool
    @Published public var copiesNew: Bool { didSet { own.set(copiesNew, forKey: "copiesNew") } }
    @Published var cleanUp: CleanUp { didSet { own.set(try? JSONEncoder().encode(cleanUp), forKey: "cleanUp") } }

    private nonisolated static let keys = [("location", "previousLocation"), ("location-last", "previousLocationLast"), ("show-thumbnail", "previousShowThumbnail")]
    private nonisolated static let observedKeys = ["location", "show-thumbnail"]
    private nonisolated static let savedLocationLastKey = "hasSavedPreviousLocationLast"

    public init(system: UserDefaults? = nil,
                own: UserDefaults = .standard,
                ownFolder: URL = FileManager.default.homeDirectoryForCurrentUser
                    .appendingPathComponent("Pictures/Screenshots", isDirectory: true),
                apply: (() -> Void)? = nil) {
        let systemDefaults = system ?? UserDefaults(suiteName: "com.apple.screencapture")!
        self.system = systemDefaults
        self.own = own
        self.ownFolder = ownFolder
        self.apply = apply ?? (system == nil ? Self.restartSystemUIServer : {})
        isOn = own.bool(forKey: "isOn")
        hidesThumbnail = own.object(forKey: "hidesThumbnail") as? Bool ?? true
        copiesNew = own.object(forKey: "copiesNew") as? Bool ?? true
        cleanUp = own.data(forKey: "cleanUp").flatMap { try? JSONDecoder().decode(CleanUp.self, from: $0) } ?? CleanUp()
        super.init()
        if isOn { migrateLegacyInstallIfNeeded() }
        thumbnailChanged() // It may have been changed while Glimt wasn't running.
        // Also notices when these are changed in macOS's ⇧⌘5 options.
        for key in Self.observedKeys { systemDefaults.addObserver(self, forKeyPath: key, context: nil) }
    }

    deinit { for key in Self.observedKeys { system.removeObserver(self, forKeyPath: key) } }

    public override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                                      change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        DispatchQueue.main.async { [weak self] in
            if keyPath == "location" { self?.locationChanged() } else { self?.thumbnailChanged() }
        }
    }

    private func locationChanged() {
        objectWillChange.send()
        onFolderChange()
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
        if isOn {
            system.set(!hides, forKey: "show-thumbnail")
            applySettings()
        }
    }

    /// Where macOS saves screenshots now.
    public var folder: URL {
        guard let path = system.string(forKey: "location"), !path.isEmpty else { return ownFolder }
        return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
    }

    /// Whether macOS has no custom folder set (so it saves to the Desktop).
    public var isLocationUnset: Bool { system.string(forKey: "location").map(\.isEmpty) ?? true }

    /// Whether macOS is set to save screenshots in Glimt's own folder.
    public var savesInOwnFolder: Bool {
        guard let path = system.string(forKey: "location"), !path.isEmpty else { return false }
        return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true).standardizedFileURL.path
            == ownFolder.standardizedFileURL.path
    }

    public func turnOn() throws {
        guard !isOn else { return }
        try FileManager.default.createDirectory(at: ownFolder, withIntermediateDirectories: true)
        for (key, saved) in Self.keys { own.set(system.object(forKey: key), forKey: saved) }
        own.set(true, forKey: Self.savedLocationLastKey)
        own.set(true, forKey: "isOn")
        system.set(ownFolder.path, forKey: "location")
        system.set(ownFolder.path, forKey: "location-last")
        system.set(!hidesThumbnail, forKey: "show-thumbnail")
        applySettings()
        isOn = true
    }

    /// Points macOS back to Glimt's own folder while Glimt is already on.
    public func useOwnFolder() throws {
        guard isOn else { return }
        try FileManager.default.createDirectory(at: ownFolder, withIntermediateDirectories: true)
        savePreviousLocationLastIfNeeded()
        system.set(ownFolder.path, forKey: "location")
        system.set(ownFolder.path, forKey: "location-last")
        applySettings()
        objectWillChange.send()
    }

    public func turnOff() {
        guard isOn else { return }
        let hasSavedLocationLast = own.bool(forKey: Self.savedLocationLastKey)
        for (key, saved) in Self.keys {
            if key == "location-last", !hasSavedLocationLast { continue }
            if let old = own.object(forKey: saved) { system.set(old, forKey: key) } else { system.removeObject(forKey: key) }
            own.removeObject(forKey: saved)
        }
        own.removeObject(forKey: Self.savedLocationLastKey)
        own.set(false, forKey: "isOn")
        applySettings()
        isOn = false
    }

    private func migrateLegacyInstallIfNeeded() {
        guard !own.bool(forKey: Self.savedLocationLastKey) else { return }
        savePreviousLocationLastIfNeeded()
        // An older version may already have written `location` without reloading SystemUIServer or updating `location-last`.
        if savesInOwnFolder {
            system.set(ownFolder.path, forKey: "location-last")
            applySettings()
        }
    }

    private func savePreviousLocationLastIfNeeded() {
        guard !own.bool(forKey: Self.savedLocationLastKey) else { return }
        own.set(system.object(forKey: "location-last"), forKey: "previousLocationLast")
        own.set(true, forKey: Self.savedLocationLastKey)
    }

    public func createFolder() throws {
        try FileManager.default.createDirectory(at: isOn ? folder : ownFolder, withIntermediateDirectories: true)
    }

    private func applySettings() {
        system.synchronize()
        apply()
    }

    private nonisolated static func restartSystemUIServer() {
        DispatchQueue.global(qos: .utility).async {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            task.arguments = ["SystemUIServer"]
            try? task.run()
            task.waitUntilExit()
        }
    }
}
