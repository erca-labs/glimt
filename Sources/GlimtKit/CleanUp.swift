import Foundation

/// Which screenshots are old enough to be moved to the Trash. Never, until the owner has chosen an age and seen how many go.
struct CleanUp: Codable, Equatable {
    static let ages = [1, 3, 6, 12]

    /// Nil is never.
    var months: Int?
    var onlyRecordings = false
    /// The folder it was chosen for. Screenshots that already are in another one are not a part of what the owner said yes to.
    var folder: String?
    /// When the owner said yes.
    var since = Date.distantPast

    static func age(_ months: Int) -> String {
        months == 12 ? "1 year" : months == 1 ? "1 month" : "\(months) months"
    }

    func due(_ shots: [Shot], now: Date = Date(), calendar: Calendar = .current, added: (Shot) -> Date? = { $0.added }) -> [Shot] {
        guard let months, let limit = calendar.date(byAdding: .month, value: -months, to: now) else { return [] }
        return shots.filter { shot in
            guard shot.created < limit, shot.isRecording || !onlyRecordings else { return false }
            // Some disks don't know when a file was made, and say 1970.
            guard shot.created.timeIntervalSince1970 > 86400 else { return false }
            // An old one that was moved here or put back from the Trash since then would otherwise go at once. If the disk
            // doesn't know when it came, it may be one of those.
            guard let added = added(shot) else { return false }
            return added <= since || added < limit
        }
    }
}

extension [Shot] {
    var bytes: Int64 { reduce(0) { $0 + $1.bytes } }
    /// "3.4 GB"
    var size: String { bytes.formatted(ByteCountFormatStyle(style: .file, spellsOutZero: false, locale: ShotSection.locale)) }
    /// "38 screenshots and 2 recordings"
    var summary: String {
        func words(_ number: Int, _ one: String) -> String? {
            number == 0 ? nil : "\(number.formatted(.number.locale(ShotSection.locale))) \(one)\(number == 1 ? "" : "s")"
        }
        let recordings = filter(\.isRecording).count
        let both = [words(count - recordings, "screenshot"), words(recordings, "recording")].compactMap { $0 }
        return both.isEmpty ? "0 screenshots" : both.joined(separator: " and ")
    }
}
