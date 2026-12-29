import AppKit
import SwiftUI

/// The logo, the same shapes as brand/mark.svg and brand/mark-saved.svg.
enum Mark {
    private static func lids() -> CGMutablePath {
        let path = CGMutablePath(), r = 2.5
        path.move(to: CGPoint(x: 3, y: 9.9))
        path.addArc(tangent1End: CGPoint(x: 3, y: 3), tangent2End: CGPoint(x: 12, y: 3), radius: r)
        path.addArc(tangent1End: CGPoint(x: 21, y: 3), tangent2End: CGPoint(x: 21, y: 9.9), radius: r)
        path.addLine(to: CGPoint(x: 21, y: 9.9))
        path.addQuadCurve(to: CGPoint(x: 3, y: 9.9), control: CGPoint(x: 12, y: 3))
        path.closeSubpath()
        path.move(to: CGPoint(x: 3, y: 14.1))
        path.addQuadCurve(to: CGPoint(x: 21, y: 14.1), control: CGPoint(x: 12, y: 21))
        path.addArc(tangent1End: CGPoint(x: 21, y: 21), tangent2End: CGPoint(x: 12, y: 21), radius: r)
        path.addArc(tangent1End: CGPoint(x: 3, y: 21), tangent2End: CGPoint(x: 3, y: 14.1), radius: r)
        path.closeSubpath()
        return path
    }

    static func draw(in context: CGContext, size: CGFloat, saved: Bool) {
        context.saveGState()
        context.scaleBy(x: size / 24, y: size / 24)
        context.addPath(lids())
        context.fillPath()
        if saved {
            context.setLineWidth(2.2)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.addLines(between: [CGPoint(x: 8.2, y: 12.2), CGPoint(x: 11, y: 14.9), CGPoint(x: 16, y: 9.5)])
            context.strokePath()
        } else {
            context.addEllipse(in: CGRect(x: 8.5, y: 8.5, width: 7, height: 7))
            context.addEllipse(in: CGRect(x: 12, y: 9.6, width: 2.4, height: 2.4)) // The glint.
            context.fillPath(using: .evenOdd)
        }
        context.restoreGState()
    }

    static func menuBarImage(saved: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(in: context, size: 18, saved: saved)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = saved ? "Glimt, screenshot saved" : "Glimt"
        return image
    }
}
