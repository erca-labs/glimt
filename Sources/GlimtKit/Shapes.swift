import AVFoundation
import ImageIO

/// How big each screenshot is on the screen it was taken on. Read from the start of the file, without opening the picture.
@MainActor
final class Shapes {
    private var sizes: [String: CGSize] = [:]
    private let queue = DispatchQueue(label: "glimt.shapes", qos: .userInitiated)
    private var asked: Set<String> = []
    var onChange: () -> Void = {}

    static let unknown = CGSize(width: 800, height: 500)

    func size(of shot: Shot) -> CGSize {
        guard let size = sizes[shot.key], size.width > 0, size.height > 0 else { return Self.unknown }
        return size
    }

    /// The newest are read at once, so that what is seen first never moves. The rest are read in the background.
    func update(with shots: [Shot]) {
        let current = Set(shots.map(\.key))
        sizes = sizes.filter { current.contains($0.key) }
        asked.formIntersection(current)
        var later: [Shot] = []
        for (at, shot) in shots.enumerated() where sizes[shot.key] == nil {
            if at < 40, !shot.isRecording { sizes[shot.key] = Self.read(shot) ?? .zero }
            else if asked.insert(shot.key).inserted { later.append(shot) }
        }
        guard !later.isEmpty else { return }
        queue.async { [weak self] in
            let read = later.map { ($0.key, Self.read($0) ?? .zero) }
            DispatchQueue.main.async { MainActor.assumeIsolated {
                guard let self else { return }
                for (key, size) in read where self.asked.remove(key) != nil { self.sizes[key] = size }
                self.onChange()
            } }
        }
    }

    nonisolated static func read(_ shot: Shot) -> CGSize? {
        if shot.isRecording {
            guard let track = AVURLAsset(url: shot.url).tracks(withMediaType: .video).first else { return nil }
            let size = track.naturalSize.applying(track.preferredTransform)
            return CGSize(width: abs(size.width) / 2, height: abs(size.height) / 2)
        }
        guard let source = CGImageSourceCreateWithURL(shot.url as CFURL, nil),
              let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = facts[kCGImagePropertyPixelWidth] as? Double, let height = facts[kCGImagePropertyPixelHeight] as? Double else { return nil }
        // A Retina screen gives 144 dots per inch, which is 2 pixels for each point.
        let scale = max((facts[kCGImagePropertyDPIWidth] as? Double ?? 72) / 72, 1)
        return CGSize(width: width / scale, height: height / scale)
    }
}
