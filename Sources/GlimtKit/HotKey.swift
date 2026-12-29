import AppKit
import Carbon.HIToolbox
import SwiftUI

struct Shortcut: Codable, Equatable {
    var keyCode: UInt32
    var modifiers: UInt32 // Carbon's
    var key: String

    static let standard = Shortcut(keyCode: UInt32(kVK_ANSI_2), modifiers: UInt32(cmdKey | shiftKey), key: "2")

    init(keyCode: UInt32, modifiers: UInt32, key: String) { (self.keyCode, self.modifiers, self.key) = (keyCode, modifiers, key) }

    /// Nil unless it has ⌘, ⌃ or ⌥, so that it can't get in the way of typing.
    init?(_ event: NSEvent) {
        var modifiers = 0
        if event.modifierFlags.contains(.command) { modifiers |= cmdKey }
        if event.modifierFlags.contains(.shift) { modifiers |= shiftKey }
        if event.modifierFlags.contains(.option) { modifiers |= optionKey }
        if event.modifierFlags.contains(.control) { modifiers |= controlKey }
        guard modifiers & (cmdKey | optionKey | controlKey) != 0,
              let key = event.characters(byApplyingModifiers: [])?.uppercased(), key.count == 1,
              let first = key.unicodeScalars.first, first.value > 32, !(0xF700...0xF8FF).contains(first.value) else { return nil }
        self.init(keyCode: UInt32(event.keyCode), modifiers: UInt32(modifiers), key: key)
    }

    /// In Apple's order: ⌃⌥⇧⌘.
    var text: String {
        [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
            .filter { modifiers & UInt32($0.0) != 0 }.map(\.1).joined() + key
    }

    var isUsedByMacOS: Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let all = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return all.contains {
            $0[kHISymbolicHotKeyEnabled as String] as? Bool == true
                && ($0[kHISymbolicHotKeyCode as String] as? NSNumber)?.uint32Value == keyCode
                && ($0[kHISymbolicHotKeyModifiers as String] as? NSNumber)?.uint32Value == modifiers
        }
    }
}

/// The shortcut that works in every app.
@MainActor
public final class HotKey: ObservableObject {
    @Published private(set) var shortcut: Shortcut
    @Published private(set) var problem: String?
    var action: () -> Void = {}

    private let defaults: UserDefaults
    private var registered: EventHotKeyRef?
    private var handler: EventHandlerRef?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        shortcut = defaults.data(forKey: "shortcut").flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .standard
    }

    func start() {
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            let me = Unmanaged<HotKey>.fromOpaque(context!).takeUnretainedValue()
            MainActor.assumeIsolated { me.action() }
            return noErr
        }, 1, &kind, Unmanaged.passUnretained(self).toOpaque(), &handler)
        register()
    }

    func change(to new: Shortcut) {
        shortcut = new
        defaults.set(try? JSONEncoder().encode(new), forKey: "shortcut")
        register()
    }

    /// Off while a new shortcut is being recorded.
    func pause() { if let registered { UnregisterEventHotKey(registered) }; registered = nil }

    func register() {
        pause()
        if shortcut.isUsedByMacOS { problem = "macOS already uses \(shortcut.text). Choose another."; return }
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, EventHotKeyID(signature: 0x474C_4D54, id: 1),
                                         GetApplicationEventTarget(), 0, &registered)
        problem = status == noErr ? nil : "Another app already uses \(shortcut.text). Choose another."
    }
}

/// Shows the shortcut. Click it, then press a new one.
struct ShortcutRecorder: View {
    @ObservedObject var hotKey: HotKey
    @State private var monitor: Any?

    var body: some View {
        Button(monitor == nil ? hotKey.shortcut.text : "Press a shortcut…") { monitor == nil ? record() : stop() }
            .accessibilityLabel("Shortcut, \(hotKey.shortcut.text)")
            .onDisappear { if monitor != nil { stop() } }
    }

    private func record() {
        hotKey.pause()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) { stop() }
            else if let new = Shortcut(event) { hotKey.change(to: new); stop() }
            else { NSSound.beep() }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        hotKey.register()
    }
}
