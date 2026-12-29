import AppKit
import SwiftUI

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model: AppModel
    private let hotKey = HotKey()
    private lazy var panel = PanelController(model: model)
    private var icon: NSStatusItem!
    private var settingsWindow: NSWindow?
    private var welcomeWindow: NSWindow?
    private var iconReset: DispatchWorkItem?

    public init(updates: Updates) {
        model = AppModel(settings: ScreenshotSettings(), updates: updates)
        super.init()
    }

    public func applicationDidFinishLaunching(_ note: Notification) {
        makeMainMenu()
        icon = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        icon.autosaveName = "Glimt"
        icon.button?.image = Mark.menuBarImage(saved: false)
        icon.button?.toolTip = "Glimt"
        icon.button?.target = self
        icon.button?.action = #selector(iconPressed)
        icon.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])

        model.onCapture = { [weak self] _ in self?.showSaved() }
        model.openSettings = { [weak self] in self?.showSettings() }
        hotKey.action = { [weak self] in self?.togglePanel() }
        hotKey.start()

        // A marked-up copy is usually saved when the owner leaves Preview.
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, !self.model.markUp.sessions.isEmpty else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { MainActor.assumeIsolated { self.model.markUp.collect() } }
                }
            }
        }

        let openedByLogin = NSAppleEventManager.shared().currentAppleEvent?
            .paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
        guard UserDefaults.standard.bool(forKey: "welcomed") else { return showWelcome() }
        model.updates.start()
        if !openedByLogin { openPanelWhenIconIsPlaced() }
    }

    /// Opening Glimt again from Spotlight or Applications, for when the icon is hidden.
    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if welcomeWindow?.isVisible == true { welcomeWindow?.makeKeyAndOrderFront(nil) } else { openPanel() }
        return false
    }

    // MARK: The icon and the panel

    private var iconFrame: NSRect? {
        guard let window = icon.button?.window, window.isVisible, window.frame.width > 1 else { return nil }
        return window.frame
    }

    /// macOS takes a moment to place a new icon, and says it is elsewhere until then.
    private func openPanelWhenIconIsPlaced(last: NSRect? = nil, triesLeft: Int = 12) {
        let now = iconFrame.flatMap { icon in NSScreen.screens.contains { PanelController.isInMenuBar(icon, of: $0.frame) } ? icon : nil }
        if triesLeft == 0 || (now != nil && now == last) { return openPanel() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.openPanelWhenIconIsPlaced(last: now, triesLeft: triesLeft - 1)
        }
    }

    private func openPanel() { if !panel.isOpen { panel.open(under: iconFrame) } }
    private func togglePanel() { panel.toggle(under: iconFrame) }

    @objc private func iconPressed() {
        guard NSApp.currentEvent?.type == .rightMouseDown || NSApp.currentEvent?.modifierFlags.contains(.control) == true else {
            return togglePanel()
        }
        panel.close()
        icon.menu = model.appMenu(includingOpen: { [weak self] in self?.openPanel() })
        icon.button?.performClick(nil)
        icon.menu = nil
    }

    private func showSaved() {
        iconReset?.cancel()
        icon.button?.image = Mark.menuBarImage(saved: true)
        let work = DispatchWorkItem { [weak self] in self?.icon.button?.image = Mark.menuBarImage(saved: false) }
        iconReset = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    // MARK: Windows

    private func window<Content: View>(_ title: String, _ content: Content) -> NSWindow {
        let window = GlassWindow(content)
        window.title = title
        window.isReleasedWhenClosed = false
        window.delegate = self
        return window
    }

    private func show(_ window: NSWindow) {
        if !window.isVisible { window.center() }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func showSettings() {
        panel.close()
        let window = settingsWindow ?? window("Glimt Settings", SettingsView(model: model, hotKey: hotKey))
        settingsWindow = window
        show(window)
    }

    private func showWelcome() {
        let window = window("", WelcomeView(model: model, shortcut: hotKey.shortcut.text) { [weak self] in self?.welcomeWindow?.close() })
        welcomeWindow = window
        show(window)
    }

    public func windowWillClose(_ note: Notification) {
        guard note.object as? NSWindow === welcomeWindow else { return }
        UserDefaults.standard.set(true, forKey: "welcomed")
        model.updates.start() // Not before the owner has seen that Glimt checks for updates.
    }

    /// Never seen, but it is what makes ⌘C, ⌘V, ⌘W and ⌘Q work in the settings.
    private func makeMainMenu() {
        let main = NSMenu(), app = NSMenu(), edit = NSMenu(title: "Edit"), file = NSMenu(title: "File")
        app.addItem(ActionItem("Settings…", key: ",") { [weak self] in self?.showSettings() })
        app.addItem(withTitle: "Quit Glimt", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll), keyEquivalent: "a")
        for menu in [app, file, edit] {
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        NSApp.mainMenu = main
    }
}
