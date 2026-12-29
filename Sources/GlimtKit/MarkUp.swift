import AppKit

/// Marking up is done on a copy outside the folder. It joins the screenshots once it has been changed.
@MainActor
final class MarkUp {
    struct Session: Codable, Equatable {
        let original: URL, copy: URL
        /// Where the changed copy is kept.
        var result: URL?
        let started: Date
    }

    private(set) var sessions: [Session] = []
    private let folder: URL
    private var list: URL { folder.appendingPathComponent("sessions.json") }
    /// Told about a file before it is written, so that it isn't taken for a new screenshot.
    var willAdd: (URL) -> Void = { _ in }
    var openFile: (URL) -> Void = { url in
        let preview = URL(fileURLWithPath: "/System/Applications/Preview.app")
        NSWorkspace.shared.open([url], withApplicationAt: preview, configuration: NSWorkspace.OpenConfiguration())
    }

    init(folder: URL) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        sessions = (try? JSONDecoder().decode([Session].self, from: Data(contentsOf: list))) ?? []
        collect()
        // Copies nobody has touched for a day are no longer open.
        for session in sessions where session.started < Date(timeIntervalSinceNow: -86400) {
            try? FileManager.default.removeItem(at: session.copy.deletingLastPathComponent())
        }
        sessions.removeAll { $0.started < Date(timeIntervalSinceNow: -86400) }
        save()
    }

    func start(_ shot: Shot) throws {
        let name = shot.url.deletingPathExtension().lastPathComponent + " (edited)." + shot.url.pathExtension
        let home = folder.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        let copy = home.appendingPathComponent(name)
        try FileManager.default.copyItem(at: shot.url, to: copy)
        removexattr(copy.path, "com.apple.metadata:kMDItemIsScreenCapture", 0) // Not a new capture.
        sessions.append(Session(original: shot.url, copy: copy, result: nil, started: Date()))
        save()
        openFile(copy)
    }

    /// Brings changed copies into the folder. Preview saves when it likes, so this is asked often.
    func collect() {
        let fm = FileManager.default
        for (at, session) in sessions.enumerated() where fm.fileExists(atPath: session.copy.path) {
            let reference = session.result ?? session.original
            // If the original has been deleted there is nothing to compare with, so go by the time.
            if fm.fileExists(atPath: reference.path) {
                if fm.contentsEqual(atPath: reference.path, andPath: session.copy.path) { continue }
            } else {
                let changed = (try? fm.attributesOfItem(atPath: session.copy.path)[.modificationDate] as? Date) ?? .distantPast
                if session.result != nil || changed < session.started { continue }
            }
            guard Thumbnails.isComplete(session.copy) else { continue }
            let place = session.original.deletingLastPathComponent()
            let result = session.result ?? fm.freeURL(for: session.copy.lastPathComponent, in: place)
            willAdd(result)
            guard let data = try? Data(contentsOf: session.copy), (try? data.write(to: result, options: .atomic)) != nil else { continue }
            sessions[at].result = result
            Shot.tag(result)
            save()
        }
    }

    private func save() { try? JSONEncoder().encode(sessions).write(to: list, options: .atomic) }
}
