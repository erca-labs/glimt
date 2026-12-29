import Foundation

enum Move { case left, right, up, down }

/// Where everything in the window goes: the newest screenshot big, and the rest in rows that
/// always reach both edges, whatever shapes they have.
struct Wall: Equatable {
    struct Item: Equatable, Identifiable {
        let shot: Shot
        /// The picture with its rounded corners, and the line of text under it if there is one.
        var frame: CGRect
        let box: CGSize
        /// Bigger than the box if some is cut off, and smaller if the screenshot is tiny.
        let image: CGSize
        let isBig: Bool
        var id: String { shot.id }
    }
    struct Heading: Equatable, Identifiable { let title: String; let frame: CGRect; var id: String { title } }

    static let width: CGFloat = 400, side: CGFloat = 14, gap: CGFloat = 12
    static let inner = width - 2 * side
    static let headingHeight: CGFloat = 32, lineHeight: CGFloat = 24
    static let lowest: CGFloat = 56, tallest: CGFloat = 220, tallestAlone: CGFloat = 160, tallestBig: CGFloat = 340
    /// Rows are as near this height as they can be, and nothing is too narrow for its buttons.
    static let best: CGFloat = 150, narrowest: CGFloat = 106
    /// Room for the search field that floats over the end.
    static let end: CGFloat = 76

    private(set) var items: [Item] = []
    private(set) var headings: [Heading] = []
    private(set) var height: CGFloat = 0

    init() {}

    init(_ sections: [ShotSection], isSearch: Bool = false, now: Date = Date(), size: (Shot) -> CGSize) {
        var y: CGFloat = 10
        func heading(_ title: String) {
            headings.append(Heading(title: title, frame: CGRect(x: Self.side + 6, y: y, width: Self.inner - 50, height: Self.headingHeight)))
            y += Self.headingHeight + 8
        }
        var sections = sections
        if !isSearch, let newest = sections.first?.shots.first {
            sections[0].shots.removeFirst()
            heading(ShotSection.fresh(newest, now: now))
            let shape = size(newest), box = CGSize(width: Self.inner, height: Self.height(ofRow: [shape], tallest: Self.tallestBig))
            items.append(Item(shot: newest, frame: CGRect(origin: CGPoint(x: Self.side, y: y), size: box),
                              box: box, image: Self.fill(box, with: shape), isBig: true))
            y += box.height + 12
        }
        for (at, section) in sections.enumerated() where !section.shots.isEmpty {
            heading(at == 0 && section.title == "Today" && !isSearch ? "Earlier today" : section.title)
            let shapes = section.shots.map(size)
            for row in Self.rows(shapes) {
                // One alone in its row shouldn't compete with the newest. But if it is all that was found, show it well.
                let limit = isSearch && shapes.count == 1 ? Self.tallestBig : Self.limit(row.count)
                let height = Self.height(ofRow: Array(shapes[row]), tallest: limit)
                let widths = Self.widths(ofRow: Array(shapes[row]))
                var x = Self.side
                for (shot, width) in zip(row, widths) {
                    let box = CGSize(width: width, height: height)
                    items.append(Item(shot: section.shots[shot], frame: CGRect(x: x, y: y, width: width, height: height + (isSearch ? Self.lineHeight : 0)),
                                      box: box, image: Self.fill(box, with: shapes[shot]), isBig: false))
                    x += width + Self.gap
                }
                y += height + (isSearch ? Self.lineHeight : 0) + Self.gap
            }
        }
        height = items.isEmpty ? 0 : y + Self.end - Self.gap
    }

    /// Width for each point of height. A very tall one is cut off, and counts as less tall.
    private static func shape(_ size: CGSize) -> CGFloat { min(max(size.width / size.height, 0.75), 8) }

    private static func fullHeight(ofRow sizes: [CGSize]) -> CGFloat {
        (inner - gap * CGFloat(sizes.count - 1)) / sizes.map(shape).reduce(0, +)
    }

    private static func limit(_ count: Int) -> CGFloat { count == 1 ? tallestAlone : tallest }

    private static func height(ofRow sizes: [CGSize], tallest: CGFloat) -> CGFloat {
        min(max(fullHeight(ofRow: sizes), lowest), tallest).rounded()
    }

    /// Together exactly as wide as the window.
    private static func widths(ofRow sizes: [CGSize]) -> [CGFloat] {
        let height = fullHeight(ofRow: sizes)
        var widths = sizes.map { (shape($0) * height).rounded() }
        widths[widths.count - 1] += inner - gap * CGFloat(sizes.count - 1) - widths.reduce(0, +)
        return widths
    }

    /// Which ones go in a row together, in order, so that all rows are about as high and little is cut off.
    private static func rows(_ sizes: [CGSize]) -> [Range<Int>] {
        var costs: [CGFloat] = [0], starts = [0]
        for end in 1...sizes.count {
            var least = CGFloat.infinity, start = end - 1
            for count in 1...min(3, end) {
                let row = Array(sizes[(end - count)..<end]), height = fullHeight(ofRow: row)
                if count > 1, widths(ofRow: row).contains(where: { $0 < narrowest }) { continue }
                let uneven = log(min(height, limit(count)) / best), cut = max(log(height / limit(count)), 0)
                let cost = costs[end - count] + uneven * uneven + 2 * cut
                if cost < least { (least, start) = (cost, end - count) }
            }
            costs.append(least)
            starts.append(start)
        }
        var rows: [Range<Int>] = [], end = sizes.count
        while end > 0 { rows.append(starts[end]..<end); end = starts[end] }
        return rows.reversed()
    }

    /// Fills the box, and is cut from the bottom or the right. A tiny one is only made half as big again, and lies in the middle.
    private static func fill(_ box: CGSize, with size: CGSize) -> CGSize {
        let scale = min(max(box.width / size.width, box.height / size.height), 1.5)
        return CGSize(width: max(size.width * scale, 1), height: max(size.height * scale, 1))
    }

    /// What can be seen, and a screenful above and below.
    func items(from top: CGFloat, screen: CGFloat) -> [Item] {
        items.filter { $0.frame.maxY > top - screen && $0.frame.minY < top + 2 * screen }
    }

    /// The screenshot an arrow key leads to.
    func shot(_ move: Move, from id: String?) -> Shot? {
        guard let id, let at = items.firstIndex(where: { $0.id == id }) else { return items.first?.shot }
        let here = items[at].frame
        /// The one in that row that is most in line with this one.
        func nearest(_ row: CGFloat?) -> Item? {
            items.filter { $0.frame.minY == row }.min { abs($0.frame.midX - here.midX) < abs($1.frame.midX - here.midX) }
        }
        let next: Item? = switch move {
        case .left: at > 0 ? items[at - 1] : nil
        case .right: at + 1 < items.count ? items[at + 1] : nil
        case .up: nearest(items.last { $0.frame.minY < here.minY }?.frame.minY)
        case .down: nearest(items.first { $0.frame.minY > here.minY }?.frame.minY)
        }
        return (next ?? items[at]).shot
    }

    /// The one to choose when this one goes away.
    func neighbour(of id: String) -> Shot? {
        guard let at = items.firstIndex(where: { $0.id == id }) else { return nil }
        return at + 1 < items.count ? items[at + 1].shot : at > 0 ? items[at - 1].shot : nil
    }
}
