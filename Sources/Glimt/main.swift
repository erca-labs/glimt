import AppKit
import GlimtKit

MainActor.assumeIsolated {
    let updates = Updates()
    updates.updater = SparkleUpdater(for: updates)
    let delegate = AppDelegate(updates: updates)
    NSApplication.shared.delegate = delegate
    NSApplication.shared.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { NSApplication.shared.run() }
}
