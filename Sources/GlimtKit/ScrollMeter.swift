import AppKit
import os

/// For finding out why scrolling is uneven on a real Mac. Off unless it is asked for:
/// `defaults write dev.erca.glimt measureScrolling -bool true`. Only times are written, to macOS's own log on this Mac.
@MainActor
final class ScrollMeter: NSObject {
    static let isWanted = UserDefaults.standard.bool(forKey: "measureScrolling")
    private static let log = Logger(subsystem: "dev.erca.glimt", category: "scroll")

    private weak var clip: NSClipView?
    private var link: CADisplayLink?
    private var observer: CFRunLoopObserver?
    private var lastFrame = 0.0, lastPlace: CGFloat = 0, woke = 0.0
    private var gaps: [Double] = [], work: [Double] = [], delays: [Double] = [], moves: [CGFloat] = []

    func start(_ clip: NSClipView) {
        guard link == nil else { return }
        self.clip = clip
        (gaps, work, delays, moves) = ([], [], [], [])
        (lastFrame, lastPlace, woke) = (0, clip.bounds.minY, CACurrentMediaTime())
        link = clip.displayLink(target: self, selector: #selector(frame))
        link?.add(to: .main, forMode: .common)
        observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity([.afterWaiting, .beforeWaiting]).rawValue, true, .max) { [weak self] _, now in
            MainActor.assumeIsolated {
                guard let self else { return }
                if now == .afterWaiting { self.woke = CACurrentMediaTime() } else { self.work.append(CACurrentMediaTime() - self.woke) }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }

    /// How long ago the fingers moved.
    func moved() {
        if let event = NSApp.currentEvent, event.type == .scrollWheel { delays.append(ProcessInfo.processInfo.systemUptime - event.timestamp) }
    }

    @objc private func frame(_ link: CADisplayLink) {
        if lastFrame > 0 { gaps.append(link.timestamp - lastFrame) }
        lastFrame = link.timestamp
        let place = clip?.bounds.minY ?? 0
        moves.append(place - lastPlace)
        lastPlace = place
    }

    func stop() {
        link?.invalidate()
        link = nil
        if let observer { CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes) }
        observer = nil
        guard gaps.count > 5 else { return }
        func ms(_ seconds: Double?) -> String { String(format: "%.1f", (seconds ?? 0) * 1000) }
        func part(_ all: [Double], _ share: Double) -> Double? { all.isEmpty ? nil : all.sorted()[Int(Double(all.count - 1) * share)] }
        // Frames where nothing moved, between frames where something did.
        let inside = moves.drop { $0 == 0 }.reversed().drop { $0 == 0 }
        let first = moves.firstIndex { $0 != 0 } ?? 0
        Self.log.notice("""
        frames \(self.gaps.count) late \(self.gaps.filter { $0 > 0.025 }.count) longest \(ms(self.gaps.max()), privacy: .public) | \
        work middle \(ms(part(self.work, 0.5)), privacy: .public) 95% \(ms(part(self.work, 0.95)), privacy: .public) worst \(ms(self.work.max()), privacy: .public) over16 \(self.work.filter { $0 > 0.016 }.count) | \
        delay middle \(ms(part(self.delays, 0.5)), privacy: .public) worst \(ms(self.delays.max()), privacy: .public) | \
        stood still \(inside.filter { $0 == 0 }.count)/\(inside.count) first move at frame \(first) distance \(Int(self.moves.map(abs).reduce(0, +)))
        """)
    }
}
