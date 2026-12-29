import AppKit
import AVFoundation

struct Thumbnail { let image: CGImage; let duration: String? }

/// Small pictures for the grid, made when they are first seen.
@MainActor
final class Thumbnails {
    private final class Box { let value: Thumbnail; init(_ value: Thumbnail) { self.value = value } }
    private let cache = NSCache<NSString, Box>()
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 4
        queue.qualityOfService = .userInitiated
        return queue
    }()

    init() { cache.totalCostLimit = 150_000_000 }

    private func key(_ shot: Shot, _ pixels: Int) -> NSString { "\(shot.key)-\(pixels)" as NSString }

    /// The longest side, in pixels, for a picture this big on a Retina screen.
    static func pixels(for size: CGSize) -> Int { Int(min(max(size.width, size.height) * 2, 4000)) }

    func cached(_ shot: Shot, pixels: Int = 480) -> Thumbnail? { cache.object(forKey: key(shot, pixels))?.value }

    @discardableResult
    func load(_ shot: Shot, pixels: Int = 480) async -> Thumbnail? {
        if let hit = cached(shot, pixels: pixels) { return hit }
        let made: Thumbnail? = await withCheckedContinuation { done in
            queue.addOperation { done.resume(returning: Self.make(shot, pixels: pixels)) }
        }
        if let made { cache.setObject(Box(made), forKey: key(shot, pixels), cost: made.image.bytesPerRow * made.image.height) }
        return made
    }

    nonisolated static func make(_ shot: Shot, pixels: Int) -> Thumbnail? {
        if shot.isRecording {
            let asset = AVURLAsset(url: shot.url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: pixels, height: pixels)
            guard let image = try? generator.copyCGImage(at: .zero, actualTime: nil) else { return nil }
            let seconds = Int(asset.duration.seconds.rounded())
            return Thumbnail(image: ready(image), duration: String(format: "%d:%02d", seconds / 60, seconds % 60))
        }
        guard let source = CGImageSourceCreateWithURL(shot.url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: pixels,
              ] as CFDictionary) else { return nil }
        return Thumbnail(image: ready(image), duration: nil)
    }

    /// In the layout that the screen uses, or macOS converts it on the main thread the first time it is drawn.
    nonisolated private static func ready(_ image: CGImage) -> CGImage {
        let space = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return image }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage() ?? image
    }

    nonisolated static func isComplete(_ url: URL) -> Bool {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0 else { return false }
        return CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
    }
}

enum Clipboard {
    /// A screenshot is copied as a picture, and a recording as a file.
    @discardableResult
    static func copy(_ shot: Shot, to board: NSPasteboard) -> Bool {
        if shot.isRecording {
            board.clearContents()
            return board.writeObjects([shot.url as NSURL])
        }
        guard var data = try? Data(contentsOf: shot.url) else { return false }
        if shot.url.pathExtension.lowercased() != "png" {
            guard let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) else { return false }
            data = png
        }
        board.clearContents()
        return board.setData(data, forType: .png)
    }
}
