import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

/// The window under the menu bar icon. It takes the keyboard without making Glimt the active app,
/// so the app the owner was in is still there to paste or drop into.
@MainActor
final class PanelController {
    private final class Panel: NSPanel { override var canBecomeKey: Bool { true } }

    let panel: NSPanel
    private let model: AppModel
    private var monitors: [Any] = []
    private var watching: Set<AnyCancellable> = []
    private var placeUnder: (icon: NSRect?, area: NSRect)?
    private var closedAt = Date.distantPast
    var isOpen: Bool { panel.isVisible }

    init(model: AppModel) {
        self.model = model
        panel = Panel(contentRect: Glass.windowFrame(around: NSRect(x: 0, y: 0, width: Wall.width, height: GridView.height)), styleMask: [.borderless, .nonactivatingPanel],
                      backing: .buffered, defer: false)
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        if #available(macOS 26, *) { panel.hasShadow = false } else { panel.hasShadow = true }
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.setAccessibilityLabel("Glimt")

        let content = NSHostingView(rootView: GridView(model: model))
        content.sizingOptions = []
        let all = NSView(frame: NSRect(origin: .zero, size: panel.frame.size)), glass = Glass.back(content)
        glass.frame = Glass.glassFrame(in: all.bounds)
        glass.autoresizingMask = [.width, .height]
        all.addSubview(glass)
        panel.contentView = all
        // The first screenshots can arrive, or Glimt be turned on, while it is open. It grows, but never shrinks under the pointer.
        model.$wall.map(\.height).removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.grow() } }.store(in: &watching)
        model.closeWindow = { [weak self] in self?.close() }
    }

    func toggle(under icon: NSRect?) {
        if isOpen { close() }
        // The click on the icon that closed it shouldn't open it again.
        else if Date().timeIntervalSince(closedAt) > 0.25 { open(under: icon) }
    }

    func open(under icon: NSRect?) {
        let iconScreen = icon.flatMap { icon in NSScreen.screens.first { Self.isInMenuBar(icon, of: $0.frame) } }
        let pointer = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let area = (iconScreen ?? pointer)?.visibleFrame else { return }
        let place = iconScreen == nil ? nil : icon
        placeUnder = (place, area)
        model.windowOpened()
        panel.setFrame(Glass.windowFrame(around: Self.frame(under: place, in: area, height: GridView.height(for: model))), display: false)
        panel.makeKeyAndOrderFront(nil)
        panel.invalidateShadow()

        monitors = [
            NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, event.window === self.panel || NSApp.keyWindow === self.panel else { return event }
                return self.handle(event) ? nil : event
            },
            // A click on the shadow is a click elsewhere.
            NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
                guard let self, event.window === self.panel, !Glass.glassFrame(in: self.panel.frame).contains(NSEvent.mouseLocation) else { return event }
                self.close()
                return nil
            },
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in self?.close() },
        ].compactMap { $0 }
    }

    private func grow() {
        guard isOpen, let placeUnder else { return }
        let frame = Glass.windowFrame(around: Self.frame(under: placeUnder.icon, in: placeUnder.area, height: GridView.height(for: model)))
        if frame.height > panel.frame.height { panel.setFrame(frame, display: true) }
    }

    /// Before macOS has placed an icon, and when there is no room for it, it says it is at the left edge or below the screen.
    /// The left edge is the Apple menu's, so no icon is ever there.
    static func isInMenuBar(_ icon: NSRect, of screen: NSRect) -> Bool {
        icon.height > 0 && icon.minX > screen.minX + 1 && icon.maxX <= screen.maxX + 1 && abs(icon.maxY - screen.maxY) < 4
    }

    /// Centred under the icon, or in the right corner if the icon can't be seen.
    static func frame(under icon: NSRect?, in area: NSRect, height: CGFloat) -> NSRect {
        let width = Wall.width, right = area.maxX - width - 8
        let x = icon.map { min(max($0.midX - width / 2, area.minX + 8), right) } ?? right
        let height = min(height, area.height - 16)
        return NSRect(x: x.rounded(), y: (area.maxY - height - 6).rounded(), width: width, height: height)
    }

    func close() {
        guard isOpen else { return }
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        closedAt = Date()
        panel.orderOut(nil)
        model.windowClosed()
    }

    /// True if the key was for the grid and not for the search field.
    func handle(_ event: NSEvent) -> Bool {
        let field = panel.firstResponder as? NSTextView
        let hasMarkedText = field?.hasMarkedText() ?? false
        if hasMarkedText { return false } // In the middle of typing a letter that takes several keys.
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let key = Int(event.keyCode)
        let chosen = model.shot(model.chosen)

        if flags.isEmpty {
            switch key {
            case kVK_Escape: close(); return true
            case kVK_UpArrow: move(.up); return true
            case kVK_DownArrow: move(.down); return true
            case kVK_LeftArrow, kVK_RightArrow:
                // In a search, the arrows belong to the text until the ring has been moved.
                guard model.query.isEmpty || model.chosenBy == .keys else { return false }
                move(key == kVK_LeftArrow ? .left : .right)
                return true
            case kVK_Return, kVK_ANSI_KeypadEnter:
                if let shot = chosen ?? model.wall.items.first?.shot { model.copy(shot) }
                return true
            default: return false
            }
        }
        guard flags == .command else {
            if flags == [.command, .shift], event.charactersIgnoringModifiers?.lowercased() == "z" {
                return NSApp.sendAction(Selector(("redo:")), to: nil, from: nil)
            }
            return false
        }
        if key == kVK_Delete { if let chosen { model.trash(chosen); return true }; return false }
        // Glimt isn't the active app, so its menus don't hear these.
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "c":
            if let field, field.selectedRange().length > 0 { field.copy(nil) } else if let chosen { model.copy(chosen) }
            return true
        case "z":
            if model.trashed.isEmpty { return NSApp.sendAction(Selector(("undo:")), to: nil, from: nil) }
            model.undoTrash()
            return true
        case "v": field?.paste(nil); return true
        case "x": field?.cut(nil); return true
        case "a": field?.selectAll(nil); return true
        case ",": model.openSettings(); return true
        case "w": close(); return true
        case "q": NSApp.terminate(nil); return true
        default: return false
        }
    }

    private func move(_ way: Move) {
        MouseView.stillAt = NSEvent.mouseLocation
        model.choose(model.wall.shot(way, from: model.chosen)?.id, by: .keys)
    }
}
