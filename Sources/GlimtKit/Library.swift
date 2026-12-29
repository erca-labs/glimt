import Foundation

/// The screenshots in the folder, kept in step with the disk.
@MainActor
public final class Library: ObservableObject {
    @Published public private(set) var shots: [Shot] = []
    @Published public private(set) var folderIsMissing = false
    /// macOS or the owner has said no to reading the folder.
    @Published public private(set) var folderIsBlocked = false
    @Published public private(set) var hasLoaded = false
    /// What is in the folder is known.
    var isReadable: Bool { hasLoaded && !folderIsMissing && !folderIsBlocked }
    /// A screenshot or recording that macOS just saved.
    public var onCapture: (Shot) -> Void = { _ in }

    private(set) var folder: URL?
    private var onlyCaptures = false
    private var source: DispatchSourceFileSystemObject?
    private var known: (inodes: Set<UInt64>, names: Set<String>)?
    private let queue = DispatchQueue(label: "glimt.library", qos: .userInitiated)
    private var generation = 0
    private var expected: Set<String> = []

    /// Glimt is about to put this file here itself, so it is no new capture.
    func expect(_ url: URL) { expected.insert(url.lastPathComponent) }

    public init() {}

    /// In Glimt's own folder everything is shown. In any other folder, only what macOS has captured.
    public func open(_ folder: URL, onlyCaptures: Bool) {
        close()
        self.folder = folder
        self.onlyCaptures = onlyCaptures
        watch()
        reload()
    }

    public func close() {
        generation += 1
        source?.cancel()
        source = nil
        folder = nil
        known = nil
        shots = []
        hasLoaded = false
        folderIsMissing = false
        folderIsBlocked = false
    }

    private func watch() {
        source?.cancel()
        source = nil
        guard let folder else { return }
        let fd = Darwin.open(folder.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let source = self.source else { return }
                if !source.data.isDisjoint(with: [.rename, .delete]) { self.source?.cancel(); self.source = nil }
                self.reload()
            }
        }
        source.setCancelHandler { Darwin.close(fd) }
        source.resume()
        self.source = source
    }

    /// Reads the folder again. Called by itself when something in it changes.
    public func reload() {
        guard let folder else { return }
        if source == nil { watch() }
        generation += 1
        let (current, onlyCaptures) = (generation, onlyCaptures)
        queue.async {
            let result = Result { try Shot.list(in: folder, onlyCaptures: onlyCaptures) }
            DispatchQueue.main.async { MainActor.assumeIsolated { if current == self.generation { self.apply(result) } } }
        }
    }

    private func apply(_ result: Result<[Shot], Error>) {
        hasLoaded = true
        switch result {
        case .failure:
            let exists = folder.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            folderIsMissing = !exists
            folderIsBlocked = exists
            shots = []
        case .success(let found):
            folderIsMissing = false
            folderIsBlocked = false
            let before = known
            known = (Set(found.map(\.inode)), Set(found.map(\.url.lastPathComponent)))
            if found != shots { shots = found }
            // New to us, and just made. A file that was renamed, edited or moved here is neither.
            guard let before else { return }
            for shot in found.reversed() where !before.inodes.contains(shot.inode)
                && !before.names.contains(shot.url.lastPathComponent) && !expected.contains(shot.url.lastPathComponent)
                && shot.created > Date(timeIntervalSinceNow: -120) {
                announce(shot, attempts: 8)
            }
        }
    }

    /// The tag and the last bytes can land just after the file appears, so try for about two seconds.
    private func announce(_ shot: Shot, attempts: Int) {
        queue.async {
            let ready = shot.isRecording ? Shot.isCapture(shot.url) : Shot.isTaggedByMacOS(shot.url) && Thumbnails.isComplete(shot.url)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if ready { self.onCapture(Shot(shot.url) ?? shot) }
                    else if attempts > 1 {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            MainActor.assumeIsolated { self.announce(shot, attempts: attempts - 1) }
                        }
                    }
                }
            }
        }
    }
}

extension FileManager {
    /// `name.png`, or `name 2.png` if that is taken.
    func freeURL(for name: String, in folder: URL) -> URL {
        let base = (name as NSString).deletingPathExtension, ext = (name as NSString).pathExtension
        var url = folder.appendingPathComponent(name), number = 2
        while fileExists(atPath: url.path) {
            url = folder.appendingPathComponent("\(base) \(number).\(ext)")
            number += 1
        }
        return url
    }
}
