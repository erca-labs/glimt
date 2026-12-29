import AppKit
import GlimtKit
import Sparkle

/// Everything Glimt does online. Nothing else in it uses the network.
///
/// - Once a day, if the owner hasn't turned it off, and when "Check for Updates…" is chosen: fetches the list of versions
///   (`SUFeedURL` in Info.plist) from GitHub.
/// - When the owner chooses to install a new version: fetches it from GitHub. It is only opened if it is signed with the key
///   that belongs to `SUPublicEDKey`.
///
/// Like any server, GitHub sees the IP address. The request has no version, language, identifier or anything else about the owner.
@MainActor
final class SparkleUpdater: NSObject, Updater, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    private unowned let updates: Updates
    private lazy var controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)

    /// Nothing without a key, because then no update can be trusted.
    init?(for updates: Updates) {
        guard Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") is String else { return nil }
        self.updates = updates
        super.init()
        // Otherwise the versions of Glimt and Sparkle, and the owner's language, are sent along.
        controller.updater.userAgentString = "Glimt"
        controller.updater.httpHeaders = ["Accept-Language": "en"]
    }

    var checksAutomatically: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    func start() { controller.startUpdater() }
    func check() { controller.checkForUpdates(nil) }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) { updates.found(item.displayVersionString) }
    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) { updates.found(nil) }
    func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice, forUpdate item: SUAppcastItem, state: SPUUserUpdateState) {
        if choice == .skip { updates.found(nil) }
    }

    // Glimt never pops up by itself. When it finds something, "Update" is there the next time its window is opened.
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }
    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool { false }
}
