import AppKit
import SwiftUI

/// macOS's own Liquid Glass, or its frosted material before macOS 26.
enum Glass {
    static let radius: CGFloat = 28
    /// For what lies on the glass. Without this, it can't be told from it.
    static func tint(_ scheme: ColorScheme) -> Color { scheme == .dark ? Color(white: 0.2).opacity(0.5) : .white.opacity(0.6) }

    /// Room for the shadow, which the glass draws itself. Above is only the gap to the menu bar, so that its icons can be clicked.
    static let room = NSEdgeInsets(top: 6, left: 40, bottom: 48, right: 40)

    static func windowFrame(around glass: NSRect) -> NSRect {
        NSRect(x: glass.minX - room.left, y: glass.minY - room.bottom,
               width: glass.width + room.left + room.right, height: glass.height + room.top + room.bottom)
    }
    static func glassFrame(in window: NSRect) -> NSRect {
        NSRect(x: window.minX + room.left, y: window.minY + room.bottom,
               width: window.width - room.left - room.right, height: window.height - room.top - room.bottom)
    }

    /// The back of a window, with the content on it.
    static func back(_ content: NSView, radius: CGFloat = radius) -> NSView {
        content.autoresizingMask = [.width, .height]
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = radius
            // Beside the glass, and not as its contentView: then macOS blends the whole window again in every frame,
            // which takes 40 ms, and scrolling shows only 20 frames a second.
            let both = NSView()
            for view in [glass, content] {
                view.frame = both.bounds
                view.autoresizingMask = [.width, .height]
                both.addSubview(view)
            }
            return both
        }
        let back = NSVisualEffectView()
        back.material = .popover
        back.state = .active
        back.wantsLayer = true
        back.layer?.cornerRadius = radius
        back.layer?.cornerCurve = .continuous
        back.layer?.masksToBounds = true
        // The old material alone turns murky over a dark window, and the text hard to read.
        let shade = NSBox()
        shade.boxType = .custom
        shade.borderWidth = 0
        shade.fillColor = .windowBackgroundColor.withAlphaComponent(0.8)
        for view in [shade, content] {
            view.frame = back.bounds
            view.autoresizingMask = [.width, .height]
            back.addSubview(view)
        }
        return back
    }
}

/// Over a dark window, light glass is a flat grey. This keeps it light, and still lets the colours behind through.
struct Veil: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View { Color.white.opacity(scheme == .dark ? 0 : 0.45).ignoresSafeArea() }
}

/// A window with a title and a close button, on the same glass as the rest.
final class GlassWindow: NSWindow {
    private var sizing: NSKeyValueObservation?

    init(_ content: some View) {
        super.init(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        titlebarAppearsTransparent = true
        isOpaque = false
        backgroundColor = .clear
        isMovableByWindowBackground = true
        let host = NSHostingController(rootView: content.background(Veil()))
        host.sizingOptions = [.preferredContentSize]
        let view = Glass.back(host.view, radius: 16)
        contentView = view
        setContentSize(host.sizeThatFits(in: CGSize(width: 1000, height: 1000)))
        // The welcome window has three steps, and they are not equally high.
        sizing = host.observe(\.preferredContentSize) { [weak self] host, _ in
            MainActor.assumeIsolated {
                let size = host.preferredContentSize
                guard let self, size.height > 0, size != self.frame.size else { return }
                self.setFrame(NSRect(x: self.frame.midX - size.width / 2, y: self.frame.maxY - size.height, width: size.width, height: size.height), display: true)
            }
        }
        self.host = host
    }
    private var host: NSViewController?
}

/// macOS's own glass button can't be told from the glass it is on, so this one has some white in it.
struct QuietGlassButton: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.controlSize) private var size
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(.primary)
            .padding(.horizontal, size == .large ? 16 : 12).frame(height: size == .large ? 28 : 24).contentShape(.capsule)
            .glass(.capsule, tint: Glass.tint(scheme))
            .opacity(isEnabled ? 1 : 0.45)
    }
}

extension View {
    @ViewBuilder func glass(_ shape: some InsettableShape, tint: Color? = nil) -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular.tint(tint).interactive(), in: shape)
        } else {
            background { shape.fill(.regularMaterial); if let tint { shape.fill(tint) } }
                .overlay { shape.strokeBorder(Color(nsColor: .separatorColor)) }
        }
    }

    @ViewBuilder func glassButton(isMain: Bool = false) -> some View {
        if #available(macOS 26, *) {
            if isMain { buttonStyle(.glassProminent).buttonBorderShape(.capsule) } else { buttonStyle(QuietGlassButton()) }
        } else {
            if isMain { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        }
    }
}
