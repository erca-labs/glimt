import Foundation

/// What fetches and installs a new version. In the app that is Sparkle (Sources/Glimt/SparkleUpdater.swift).
@MainActor
public protocol Updater: AnyObject {
    var checksAutomatically: Bool { get set }
    /// Nothing goes online before this.
    func start()
    /// Shows what is new and installs it if the owner wants to, or says that there is nothing new.
    func check()
}

/// Whether there is a new version of Glimt.
@MainActor
public final class Updates: ObservableObject {
    /// The one that can be installed. Remembered, so that "Update" is still there after a restart.
    @Published public private(set) var newVersion: String?
    public var updater: Updater?
    let version: String
    private let own: UserDefaults
    private var hasStarted = false

    public init(version: String? = nil, own: UserDefaults = .standard) {
        self.version = version ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        self.own = own
        found(own.string(forKey: "newVersion"))
    }

    var isAvailable: Bool { updater != nil }
    /// For menus and the settings. The window only has room for "Update".
    var title: String { newVersion.map { "Update to \($0)…" } ?? "Check for Updates…" }

    var checksAutomatically: Bool {
        get { updater?.checksAutomatically ?? false }
        set { objectWillChange.send(); updater?.checksAutomatically = newValue }
    }

    /// Once the owner has been told what Glimt does online.
    func start() {
        guard let updater, !hasStarted else { return }
        hasStarted = true
        updater.start()
    }

    func check() {
        start()
        updater?.check()
    }

    public func found(_ found: String?) {
        newVersion = found.flatMap { $0.compare(version, options: .numeric) == .orderedDescending ? $0 : nil }
        own.set(newVersion, forKey: "newVersion")
    }
}
