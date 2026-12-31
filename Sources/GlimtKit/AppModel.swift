import AppKit
import Combine
import ServiceManagement

/// Which screenshot is pointed at. It changes often, so it is on its own: only the screenshots listen to it, not the whole window.
@MainActor
final class Choice: ObservableObject {
    enum Chooser { case pointer, keys, search }
    @Published fileprivate(set) var id: String?
    @Published fileprivate(set) var by = Chooser.pointer
    @Published fileprivate(set) var copied: String?
}

/// Everything the window shows and does.
@MainActor
public final class AppModel: ObservableObject {
    public struct Places {
        public var support: URL
        public var desktop: URL
        public init(support: URL, desktop: URL) { self.support = support; self.desktop = desktop }
        public static var standard: Places {
            let home = FileManager.default.homeDirectoryForCurrentUser
            return Places(support: home.appendingPathComponent("Library/Application Support/Glimt"),
                          desktop: home.appendingPathComponent("Desktop"))
        }
    }

    let settings: ScreenshotSettings
    let updates: Updates
    let library = Library()
    let index: TextIndex
    let thumbnails = Thumbnails()
    let shapes = Shapes()
    let markUp: MarkUp
    let places: Places
    private let board: NSPasteboard

    @Published var query = "" { didSet { if query != oldValue { MouseView.stillAt = NSEvent.mouseLocation; index.isPaused = isOpen && query.isEmpty; refilter(); choose(query.isEmpty ? nil : wall.items.first?.id, by: .search); showsUndo = false } } }
    @Published private(set) var wall = Wall()
    let choice = Choice()
    var chosen: String? { choice.id }
    var chosenBy: Choice.Chooser { choice.by }
    private(set) var copied: String? { get { choice.copied } set { if choice.copied != newValue { choice.copied = newValue } } }
    typealias Trashed = (from: URL, to: URL)
    /// What ⌘Z puts back, the last ones first. Those that were moved together come back together.
    @Published private(set) var trashed: [[Trashed]] = []
    /// What the owner has just picked in the settings, while they are asked about it.
    @Published private var proposed: CleanUp?
    /// What is being moved to the Trash now. Only one at a time, so that ⌘Z puts back all that the owner said yes to.
    private var cleaning: Task<Void, Never>?
    /// While those the owner said yes to are being moved: how many there were in `trashed` before them.
    private var batch: Int?
    private var undoesBatch = false
    var canUndo: Bool { batch != nil || !trashed.isEmpty }
    private var closedAt = Date.distantPast
    /// How long after the window was closed old ones can go. Something in it may just have been copied or dropped as a file.
    var rest: TimeInterval = 3600
    /// The tests have a Trash and answers of their own.
    var toTrash: @Sendable (URL) throws -> URL? = { url in
        var place: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &place)
        return place as URL?
    }
    var ask: (_ title: String, _ detail: String, _ button: String) -> Bool = { title, detail, button in
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.addButton(withTitle: button)
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }
    var onError: (Error) -> Void = { NSApp.activate(ignoringOtherApps: true); NSAlert(error: $0).runModal() }
    @Published var showsUndo = false
    /// Counts openings, so the grid can start from the top.
    @Published private(set) var openings = 0

    var onCapture: (Shot) -> Void = { _ in }
    var closeWindow: () -> Void = {}
    var openSettings: () -> Void = {}
    private var watching: Set<AnyCancellable> = []
    private var closing: DispatchWorkItem?

    public init(settings: ScreenshotSettings, updates: Updates? = nil, places: Places = .standard, board: NSPasteboard = .general) {
        self.settings = settings
        self.updates = updates ?? Updates()
        self.places = places
        self.board = board
        index = TextIndex(file: places.support.appendingPathComponent("text.sqlite"))
        markUp = MarkUp(folder: places.support.appendingPathComponent("Marking up"))
        markUp.willAdd = { [library] in library.expect($0) }

        library.onCapture = { [weak self] shot in
            guard let self else { return }
            if !shot.isRecording, self.settings.copiesNew { Clipboard.copy(shot, to: self.board) }
            self.onCapture(shot)
        }
        library.$shots.dropFirst().sink { [weak self] shots in
            DispatchQueue.main.async { MainActor.assumeIsolated {
                guard let self else { return }
                // An empty list while the folder is away says nothing about what was in it.
                if self.library.hasLoaded, !self.library.folderIsMissing, !self.library.folderIsBlocked { self.index.update(with: shots) }
                self.shapes.update(with: shots)
                self.refilter()
                self.warm()
                self.moveOldToTrash()
            } }
        }.store(in: &watching)
        index.$revision.dropFirst().debounce(for: .milliseconds(200), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in if self?.query.isEmpty == false { self?.refilter() } }.store(in: &watching)
        shapes.onChange = { [weak self] in self?.refilter() }
        // They get old without anything happening in the folder.
        Timer.publish(every: 3600, tolerance: 600, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.moveOldToTrash() } }.store(in: &watching)
        settings.onFolderChange = { [weak self] in self?.openFolder() }
        settings.$isOn.dropFirst().removeDuplicates().sink { [weak self] _ in DispatchQueue.main.async { self?.openFolder() } }.store(in: &watching)
        openFolder()
    }

    private func openFolder() {
        guard settings.isOn else { return library.close() }
        library.open(settings.folder, onlyCaptures: settings.folder.standardizedFileURL != settings.ownFolder.standardizedFileURL)
    }

    private func refilter() {
        let isSearch = !query.trimmingCharacters(in: .whitespaces).isEmpty
        let shots = isSearch ? library.shots.filter { index.matches($0, query) } : library.shots
        let sections = isSearch ? [ShotSection(title: shots.count == 1 ? "1 screenshot" : "\(shots.count) screenshots", shots: shots)] : ShotSection.group(shots)
        let new = Wall(sections, isSearch: isSearch) { shapes.size(of: $0) }
        if new != wall { wall = new }
        if let chosen, !shots.contains(where: { $0.id == chosen }) { choice.id = nil }
    }

    /// Makes the first pictures ready, so that they are there when the window opens and is scrolled. One at a time, newest first.
    private func warm() {
        warming?.cancel()
        let first = wall.items.prefix(24)
        warming = Task { [thumbnails] in
            for item in first where !Task.isCancelled { await thumbnails.load(item.shot, pixels: Thumbnails.pixels(for: item.image)) }
        }
    }
    private var warming: Task<Void, Never>?

    func choose(_ id: String?, by chooser: Choice.Chooser) {
        if choice.by != chooser { choice.by = chooser }
        if choice.id != id { choice.id = id }
    }

    var hasScreenshots: Bool { settings.isOn && !library.folderIsMissing && !library.folderIsBlocked && !library.shots.isEmpty }

    func shot(_ id: String?) -> Shot? { library.shots.first { $0.id == id } }

    // MARK: The window

    /// Reading text is heavy work, so it waits while the owner looks around, and goes on when they search or close the window.
    private var isOpen = false
    func windowClosed() {
        isOpen = false
        index.isPaused = false
        closedAt = Date()
    }

    func windowOpened() {
        isOpen = true
        index.isPaused = true
        closing?.cancel()
        query = ""
        choice.id = nil
        copied = nil
        showsUndo = false
        openings += 1
        markUp.collect()
        library.reload()
        refilter() // "Today" may have become "Yesterday" since last time.
    }

    private func close(after seconds: Double) {
        closing?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.closeWindow() }
        closing = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    // MARK: What can be done with a screenshot

    func copy(_ shot: Shot) {
        guard Clipboard.copy(shot, to: board) else { return show(problem: "Can’t copy this screenshot", "It may have been moved or deleted.") }
        copied = shot.id
        NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested, userInfo: [
            .announcement: "Copied", .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
        // Long enough to see, and for the second click of a double-click.
        close(after: max(0.5, NSEvent.doubleClickInterval))
    }

    func edit(_ shot: Shot) {
        closing?.cancel()
        closeWindow()
        if shot.isRecording { NSWorkspace.shared.open(shot.url); return }
        do { try markUp.start(shot) } catch { show(error) }
    }

    func reveal(_ shot: Shot) {
        closeWindow()
        NSWorkspace.shared.activateFileViewerSelecting([shot.url])
    }

    func trash(_ shot: Shot) {
        let next = wall.neighbour(of: shot.id)
        do {
            if let place = try toTrash(shot.url) { trashed.append([(shot.url, place)]); showsUndo = true }
            if chosenBy == .keys { choice.id = next?.id }
            library.reload()
        } catch { show(error) }
    }

    func undoTrash() {
        // The latest is still being moved. It stops, all of it comes back, and the choice is undone too.
        if let batch, trashed.count <= batch { undoesBatch = true; return }
        guard let last = trashed.popLast() else { return }
        var problem: Error?, left: [Trashed] = []
        for one in last {
            let home = FileManager.default.freeURL(for: one.from.lastPathComponent, in: one.from.deletingLastPathComponent())
            library.expect(home)
            do { try FileManager.default.moveItem(at: one.to, to: home) } catch {
                problem = problem ?? error
                if FileManager.default.fileExists(atPath: one.to.path) { left.append(one) }
            }
        }
        if !left.isEmpty { trashed.append(left) } // ⌘Z tries them again.
        if let problem { show(problem) }
        showsUndo = false // ⌘Z still takes back the ones before it.
        library.reload()
    }

    // MARK: Old ones

    /// What is chosen for this folder.
    var cleanUp: CleanUp {
        if let proposed { return proposed }
        return settings.cleanUp.folder == library.folder?.standardizedFileURL.path ? settings.cleanUp : CleanUp()
    }

    /// Nothing is moved, and nothing is changed, before the owner has seen how many it is about. Never can always be chosen.
    func choose(_ new: CleanUp) {
        guard let folder = library.folder?.standardizedFileURL.path, proposed == nil else { return }
        proposed = new // The settings show it, and go back if the answer is no. It also stops what goes by itself.
        Task {
            await cleaning?.value
            defer { proposed = nil }
            guard library.folder?.standardizedFileURL.path == folder else { return } // It was changed in the meantime.
            guard new.months == nil || library.isReadable else {
                if library.hasLoaded { show(problem: "Glimt can’t see the screenshots now", "Choose an age when the folder is back.") }
                return
            }
            let before = settings.cleanUp
            var new = new
            new.folder = folder
            // Those that were put back or moved here after the first yes still count from that day.
            new.since = before.months != nil && before.folder == folder ? before.since : Date()
            let old = new.due(library.shots).filter(\.isUnchanged)
            if let months = new.months, !old.isEmpty {
                let title = "Move \(old.summary) to the Trash?"
                let what = old.count == 1 ? "It is more than \(CleanUp.age(months)) old and takes" : "They are more than \(CleanUp.age(months)) old and take"
                let detail = "\(what) \(old.size). That space is free once you empty the Trash. From now on, Glimt moves \(new.onlyRecordings ? "recordings" : "screenshots and recordings") there by itself when they get that old."
                guard ask(title, detail, "Move to Trash") else { return }
            }
            settings.cleanUp = new
            guard !old.isEmpty else { return }
            let place = trashed.count
            batch = place
            cleaning = Task {
                let moved = await moveToTrash(old) { !undoesBatch }
                let undoes = undoesBatch
                (cleaning, batch, undoesBatch) = (nil, nil, false)
                // Before what the owner has moved there since. But last if ⌘Z was for this, because that takes the last.
                if !moved.isEmpty { trashed.insert(moved, at: undoes ? trashed.count : min(place, trashed.count)) }
                if undoes {
                    settings.cleanUp = before // Or the rest would go by themselves later.
                    if !moved.isEmpty { undoTrash() }
                    return
                }
                library.reload()
                let left = old.filter(\.isUnchanged).count
                if left > 0 { show(problem: "\(left) couldn’t be moved to the Trash", "They are still in the folder.") }
            }
        }
    }

    /// The owner is looking at the screenshots, or has just done so.
    private var isInUse: Bool { isOpen || Date().timeIntervalSince(closedAt) < rest }

    /// Those that have become too old since last time. Not a part of what ⌘Z puts back: the owner didn't just do this.
    func moveOldToTrash() {
        guard !isInUse, cleaning == nil, proposed == nil else { return }
        let rule = cleanUp, old = rule.due(library.shots)
        guard !old.isEmpty else { return }
        cleaning = Task {
            let moved = await moveToTrash(old) { !isInUse && cleanUp == rule }
            cleaning = nil
            if !moved.isEmpty { library.reload() }
        }
    }

    /// One by one, and only what still is what it was: a new file can have got the same name.
    private func moveToTrash(_ shots: [Shot], while isWanted: () -> Bool) async -> [Trashed] {
        let toTrash = toTrash
        var moved: [Trashed] = []
        for shot in shots {
            guard isWanted() else { break }
            let place = await Task.detached { () -> URL? in
                guard shot.isUnchanged else { return nil }
                return try? toTrash(shot.url)
            }.value
            if let place { moved.append((from: shot.url, to: place)) }
        }
        return moved
    }

    func dragEnded(accepted: Bool) { if accepted { closeWindow() } }

    // MARK: Settings

    func turnOn() { do { try settings.turnOn() } catch { show(error) } }
    func useOwnFolder() { do { try settings.useOwnFolder() } catch { show(error) } }
    func createFolder() { do { try settings.createFolder(); library.reload() } catch { show(error) } }

    var opensAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            objectWillChange.send()
            do { if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { show(error) }
        }
    }

    /// macOS asks for access to the Desktop when this reads it for the first time.
    func moveFromDesktop() {
        closeWindow()
        let target = settings.folder, desktop = places.desktop
        DispatchQueue.global(qos: .userInitiated).async {
            let found = Result { try Shot.list(in: desktop, onlyCaptures: true) }
            DispatchQueue.main.async { MainActor.assumeIsolated { self.offerToMove(found, to: target) } }
        }
    }

    private func offerToMove(_ found: Result<[Shot], Error>, to target: URL) {
        let alert = NSAlert()
        NSApp.activate(ignoringOtherApps: true)
        guard case .success(let shots) = found else {
            alert.messageText = "Glimt can’t see the Desktop"
            alert.informativeText = "Allow it under Files & Folders in System Settings, then try again."
            alert.addButton(withTitle: "Open System Settings…")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!)
            }
            return
        }
        guard !shots.isEmpty else {
            alert.messageText = "No screenshots on the Desktop"
            alert.informativeText = "There is nothing to move."
            alert.runModal()
            return
        }
        alert.messageText = "Move \(shots.summary) from the Desktop?"
        alert.informativeText = "They will be in \(target.deletingLastPathComponent().lastPathComponent) › \(target.lastPathComponent), and in Glimt."
        alert.addButton(withTitle: shots.count == 1 ? "Move" : "Move All \(shots.count)")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let failed = move(shots, to: target)
        if failed > 0 { show(problem: "\(failed) couldn’t be moved", "They are still on the Desktop.") }
    }

    @discardableResult
    func move(_ shots: [Shot], to target: URL) -> Int {
        var failed = 0
        for shot in shots {
            let place = FileManager.default.freeURL(for: shot.url.lastPathComponent, in: target)
            library.expect(place)
            do { try FileManager.default.moveItem(at: shot.url, to: place) } catch { failed += 1 }
        }
        library.reload()
        return failed
    }

    func show(_ error: Error) { onError(error) }
    func show(problem: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = problem
        alert.informativeText = detail
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

final class ActionItem: NSMenuItem {
    private let handler: () -> Void
    init(_ title: String, key: String = "", handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { handler() }
}

extension AppModel {
    func menu(for shot: Shot) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(.sectionHeader(title: ShotSection.when(shot)))
        menu.addItem(ActionItem(shot.isRecording ? "Open" : "Mark Up") { [weak self] in self?.edit(shot) })
        menu.addItem(ActionItem("Show in Finder") { [weak self] in self?.reveal(shot) })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Move to Trash") { [weak self] in self?.trash(shot) })
        return menu
    }

    func checkForUpdates() {
        closeWindow()
        updates.check()
    }

    func appMenu(includingOpen: (() -> Void)? = nil) -> NSMenu {
        let menu = NSMenu()
        if let includingOpen { menu.addItem(ActionItem("Open Glimt", handler: includingOpen)); menu.addItem(.separator()) }
        menu.addItem(ActionItem("Settings…", key: ",") { [weak self] in self?.openSettings() })
        if updates.isAvailable { menu.addItem(ActionItem(updates.title) { [weak self] in self?.checkForUpdates() }) }
        menu.addItem(ActionItem("Move from Desktop…") { [weak self] in self?.moveFromDesktop() })
        menu.items.last?.isHidden = !settings.isOn
        menu.addItem(.separator())
        menu.addItem(ActionItem("Quit Glimt", key: "q") { NSApp.terminate(nil) })
        return menu
    }
}
