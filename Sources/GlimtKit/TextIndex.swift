import Foundation
import SQLite3
import SwiftUI
import Vision

/// The text inside the screenshots. Read on this Mac, and kept only as long as the screenshot is.
@MainActor
final class TextIndex: ObservableObject {
    @Published private(set) var remaining = 0
    @Published private(set) var revision = 0

    private struct Entry { let text: String, folded: String; init(_ text: String) { (self.text, folded) = (text, TextIndex.fold(text)) } }
    private var texts: [String: Entry] = [:]
    private var db: OpaquePointer?
    private var queued: Set<String> = []
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .utility
        return queue
    }()
    /// The one that is being read is finished first.
    var isPaused: Bool { get { queue.isSuspended } set { if queue.isSuspended != newValue { queue.isSuspended = newValue } } }

    init(file: URL) {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                 attributes: [.posixPermissions: 0o700])
        guard sqlite3_open(file.path, &db) == SQLITE_OK else { db = nil; return }
        sqlite3_exec(db, "CREATE TABLE IF NOT EXISTS texts (key TEXT PRIMARY KEY, text TEXT NOT NULL)", nil, nil, nil)
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT key, text FROM texts", -1, &statement, nil) == SQLITE_OK else { return }
        while sqlite3_step(statement) == SQLITE_ROW {
            texts[String(cString: sqlite3_column_text(statement, 0))] = Entry(String(cString: sqlite3_column_text(statement, 1)))
        }
        sqlite3_finalize(statement)
    }

    deinit { sqlite3_close(db) }

    /// Reads what hasn't been read, newest first, and forgets what is gone.
    func update(with shots: [Shot]) {
        let current = Set(shots.map(\.key))
        for key in texts.keys where !current.contains(key) {
            texts[key] = nil
            run("DELETE FROM texts WHERE key = ?", key)
        }
        for shot in shots where !shot.isRecording && texts[shot.key] == nil && queued.insert(shot.key).inserted {
            remaining += 1
            queue.addOperation { [weak self] in
                let text = autoreleasepool { Self.read(shot.url) }
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.store(text, for: shot) } }
            }
        }
    }

    private func store(_ text: String?, for shot: Shot) {
        remaining -= 1
        queued.remove(shot.key)
        guard let text else { return } // Couldn't be opened. Tried again when the folder changes.
        texts[shot.key] = Entry(text)
        run("INSERT OR REPLACE INTO texts (key, text) VALUES (?, ?)", shot.key, text)
        revision += 1
    }

    private func run(_ sql: String, _ values: String...) {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return }
        for (at, value) in values.enumerated() {
            sqlite3_bind_text(statement, Int32(at + 1), value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }
        sqlite3_step(statement)
        sqlite3_finalize(statement)
    }

    /// Every word has to be somewhere in the screenshot. Case and accents don't matter.
    func matches(_ shot: Shot, _ query: String) -> Bool {
        let words = Self.fold(query).split(whereSeparator: \.isWhitespace)
        guard let text = texts[shot.key]?.folded else { return words.isEmpty }
        return words.allSatisfy { text.contains($0) }
    }

    /// The line where the words were found, with them in bold.
    func line(in shot: Shot, for query: String) -> AttributedString? {
        let words = Self.fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty, let entry = texts[shot.key] else { return nil }
        func count(_ line: Substring) -> Int { let folded = Self.fold(String(line)); return words.filter { folded.contains($0) }.count }
        var best: (line: Substring, count: Int)?
        for line in entry.text.split(whereSeparator: \.isNewline) {
            let found = count(line)
            if found > best?.count ?? 0 { best = (line, found) }
            if found == words.count { break }
        }
        guard let best else { return nil }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]
        var line = String(best.line).trimmingCharacters(in: .whitespaces)
        // Only one short line fits, so start near the first word that was found.
        if let first = words.compactMap({ line.range(of: $0, options: options)?.lowerBound }).min(), line.distance(from: line.startIndex, to: first) > 14 {
            line = "…" + line[line.index(first, offsetBy: -8)...]
        }
        var shown = AttributedString(line)
        for word in words {
            if let range = line.range(of: word, options: options), let there = Range(range, in: shown) {
                shown[there].inlinePresentationIntent = .stronglyEmphasized
                shown[there].foregroundColor = .primary
            }
        }
        return shown
    }

    func firstWords(in shot: Shot) -> String {
        (texts[shot.key]?.text ?? "").split(whereSeparator: \.isWhitespace).prefix(8).joined(separator: " ")
    }

    nonisolated static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// The owner's languages that macOS can read, then English.
    nonisolated static let languages: [String] = {
        let supported = (try? VNRecognizeTextRequest().supportedRecognitionLanguages()) ?? []
        let wanted = (Locale.preferredLanguages + ["en-US"]).compactMap { language in
            supported.first { $0 == language } ?? supported.first { $0.prefix(2) == language.prefix(2) }
        }
        return NSOrderedSet(array: wanted).array as? [String] ?? []
    }()

    nonisolated static func read(_ url: URL) -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        if !languages.isEmpty { request.recognitionLanguages = languages }
        do { try VNImageRequestHandler(url: url).perform([request]) } catch { return nil }
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
