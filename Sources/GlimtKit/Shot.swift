import Foundation

/// One screenshot or recording on disk.
public struct Shot: Identifiable, Hashable, Sendable {
    public let url: URL
    public let created: Date
    /// Stays the same when the file is renamed, and changes when its content does.
    public let key: String
    let inode: UInt64
    /// What it takes on the disk.
    let bytes: Int64

    public var id: String { url.path }
    public var isRecording: Bool { ["mov", "mp4"].contains(url.pathExtension.lowercased()) }

    static let extensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "gif", "mov", "mp4"]

    init?(_ url: URL) {
        guard Self.extensions.contains(url.pathExtension.lowercased()) else { return nil }
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return nil }
        self.url = url
        inode = info.st_ino
        bytes = Int64(info.st_blocks) * 512
        created = Date(timeIntervalSince1970: Double(info.st_birthtimespec.tv_sec) + Double(info.st_birthtimespec.tv_nsec) / 1e9)
        key = "\(info.st_ino)-\(info.st_mtimespec.tv_sec)-\(info.st_size)"
    }

    /// When it was put in the folder. Some disks don't know. Asked of a new URL, because an old one remembers its first answer.
    var added: Date? {
        try? URL(fileURLWithPath: url.path).resourceValues(forKeys: [.addedToDirectoryDateKey]).addedToDirectoryDate
    }

    /// The same file with the same content is still there.
    var isUnchanged: Bool {
        guard let now = Shot(url) else { return false }
        return now.key == key && now.created == created
    }

    /// macOS tags what it captures, whatever language the file name is in.
    static func isTaggedByMacOS(_ url: URL) -> Bool {
        getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) > 0
    }

    /// macOS doesn't tag recordings, so they are known by the name it gives them, in Swedish and in English.
    static func isCapture(_ url: URL) -> Bool {
        if isTaggedByMacOS(url) { return true }
        let name = url.lastPathComponent.precomposedStringWithCanonicalMapping
        return ["mov", "mp4"].contains(url.pathExtension.lowercased())
            && ["Screen Recording", "Skärminspelning"].contains { name.hasPrefix($0) }
    }

    /// Tags a marked-up copy the same way, so that it is shown in any folder.
    static func tag(_ url: URL) {
        guard let yes = try? PropertyListSerialization.data(fromPropertyList: true, format: .binary, options: 0) else { return }
        _ = yes.withUnsafeBytes { setxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", $0.baseAddress, yes.count, 0, 0) }
    }

    /// Newest first.
    static func list(in folder: URL, onlyCaptures: Bool) throws -> [Shot] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            .compactMap(Shot.init)
            .filter { !onlyCaptures || isCapture($0.url) }
            .sorted { ($0.created, $0.id) > ($1.created, $1.id) }
    }
}

public struct ShotSection: Identifiable, Equatable {
    public let title: String
    public var shots: [Shot]
    public var id: String { title }

    /// English words, with the owner's own calendar and 12 or 24 hour clock.
    static func english(_ locale: Locale) -> Locale {
        var parts = Locale.Components(locale: locale)
        parts.languageComponents.languageCode = "en" // The region stays, and with it the clock and the order of dates.
        parts.languageComponents.script = nil
        return Locale(components: parts)
    }
    static let locale = english(.current)

    static func group(_ shots: [Shot], now: Date = Date(), calendar: Calendar = .current) -> [ShotSection] {
        let month = DateFormatter()
        month.locale = locale
        month.calendar = calendar
        month.setLocalizedDateFormatFromTemplate("MMMM y")
        var sections: [ShotSection] = []
        for shot in shots {
            let day = calendar.startOfDay(for: shot.created)
            let age = calendar.dateComponents([.day], from: day, to: calendar.startOfDay(for: now)).day ?? 0
            let title: String
            if age <= 0 { title = "Today" }
            else if age == 1 { title = "Yesterday" }
            else if calendar.isDate(shot.created, equalTo: now, toGranularity: .weekOfYear) { title = "This Week" }
            else { title = month.string(from: shot.created) }
            if sections.last?.title == title { sections[sections.count - 1].shots.append(shot) }
            else { sections.append(ShotSection(title: title, shots: [shot])) }
        }
        return sections
    }

    private static let formatters: [String: DateFormatter] = Dictionary(uniqueKeysWithValues: ["jmm", "EEE jmm", "d MMM", "d MMM jmm", "d MMM y", "d MMM y jmm"].map {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.setLocalizedDateFormatFromTemplate($0)
        return ($0, formatter)
    })

    /// The exact time: "Today 10:58", or with the date.
    static func when(_ shot: Shot, now: Date = Date(), calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: shot.created), to: calendar.startOfDay(for: now)).day ?? 0
        guard days < 2 else { return formatters["d MMM y jmm"]!.string(from: shot.created) }
        return "\(days < 1 ? "Today" : "Yesterday") \(formatters["jmm"]!.string(from: shot.created))"
    }

    /// What to show on the picture, and something shorter for when that doesn't fit. A heading already says which day it is.
    static func label(_ shot: Shot, underHeading: Bool, now: Date = Date(), calendar: Calendar = .current) -> [String] {
        func text(_ template: String) -> String { formatters[template]!.string(from: shot.created) }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: shot.created), to: calendar.startOfDay(for: now)).day ?? 0
        if days < 2 { return underHeading ? [text("jmm")] : [when(shot, now: now, calendar: calendar), text("jmm")] }
        if days < 7 { return [text("EEE jmm"), text("jmm")] }
        if calendar.isDate(shot.created, equalTo: now, toGranularity: .year) { return [text("d MMM jmm"), text("d MMM")] }
        return [text("d MMM y jmm"), text("d MMM y"), text("d MMM")]
    }

    /// The heading over the newest one.
    static func fresh(_ shot: Shot, now: Date = Date()) -> String {
        switch now.timeIntervalSince(shot.created) {
        case ..<60: "Just now"
        case ..<3600: "\(Int(now.timeIntervalSince(shot.created) / 60)) min ago"
        default: when(shot, now: now)
        }
    }
}
