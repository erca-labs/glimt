import SwiftUI

/// A shadow around a rounded picture, drawn once and then stretched.
/// SwiftUI's own is worked out again for every picture in every frame, and scrolling can't keep up with that.
struct SoftShadow: View {
    struct Kind: Hashable { let corner: CGFloat, blur: CGFloat, down: CGFloat, strength: CGFloat }
    let kind: Kind

    init(corner: CGFloat, blur: CGFloat, down: CGFloat, strength: CGFloat) {
        kind = Kind(corner: corner, blur: blur, down: down, strength: strength)
    }

    var body: some View {
        let room = Self.room(kind), cap = room + Self.bend(kind.corner)
        Image(nsImage: Self.image(kind))
            .resizable(capInsets: EdgeInsets(top: cap, leading: cap, bottom: cap, trailing: cap))
            .padding(-room)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// The lowest and narrowest it can be around without being squeezed.
    static func smallest(corner: CGFloat) -> CGFloat { bend(corner) * 2 + 1 }

    private static func room(_ kind: Kind) -> CGFloat { (kind.blur * 2 + kind.down).rounded(.up) }
    /// A continuous corner starts to bend before its radius does.
    private static func bend(_ corner: CGFloat) -> CGFloat { (corner * 1.45).rounded(.up) }

    @MainActor private static var drawn: [Kind: NSImage] = [:]
    @MainActor private static func image(_ kind: Kind) -> NSImage {
        if let image = drawn[kind] { return image }
        let room = room(kind), side = (room + bend(kind.corner)) * 2 + 1, scale: CGFloat = 2, pixels = Int(side * scale)
        let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        context.scaleBy(x: scale, y: scale)
        let all = CGRect(x: 0, y: 0, width: side, height: side), box = all.insetBy(dx: room, dy: room)
        func shape(_ box: CGRect) -> CGPath { RoundedRectangle(cornerRadius: kind.corner, style: .continuous).path(in: box).cgPath }
        // Nothing under the picture itself: some are see-through.
        context.addRect(all)
        context.addPath(shape(box.insetBy(dx: 1, dy: 1)))
        context.clip(using: .evenOdd)
        // The shape is drawn beside the picture, so that only its shadow lands on it.
        context.setShadow(offset: CGSize(width: side * 2 * scale, height: -kind.down * scale), blur: kind.blur * 2 * scale, color: CGColor(gray: 0, alpha: kind.strength))
        context.addPath(shape(box.offsetBy(dx: -side * 2, dy: 0)))
        context.setFillColor(.black)
        context.fillPath()
        let image = NSImage(cgImage: context.makeImage()!, size: all.size)
        drawn[kind] = image
        return image
    }
}
