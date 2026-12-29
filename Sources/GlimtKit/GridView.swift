import SwiftUI

extension NSColor {
    /// Second lines. macOS's own label colours get paler on glass, down to 4.5:1 and less.
    static let quiet = NSColor(name: nil) { look in
        look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(white: 1, alpha: 0.8) : NSColor(white: 0, alpha: 0.7)
    }
}

extension Color {
    static let quiet = Color(nsColor: .quiet)
}

struct GridView: View {
    static let height: CGFloat = 650, lowest: CGFloat = 390

    @ObservedObject var model: AppModel
    @ObservedObject var library: Library
    @ObservedObject var index: TextIndex
    @ObservedObject var settings: ScreenshotSettings
    @ObservedObject var updates: Updates
    @Environment(\.colorScheme) private var scheme

    init(model: AppModel) {
        self.model = model
        library = model.library
        index = model.index
        settings = model.settings
        updates = model.updates
    }

    /// As high as what is in it, within reason.
    static func height(for model: AppModel) -> CGFloat {
        model.hasScreenshots ? min(max(model.wall.height, lowest), height) : lowest
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topTrailing) {
                HStack(spacing: 8) {
                    if updates.isAvailable, let version = updates.newVersion {
                        Button { model.checkForUpdates() } label: {
                            Text("Update").font(.system(size: 13, weight: .semibold)).padding(.horizontal, 14).frame(height: 32)
                                .contentShape(.capsule).glass(.capsule, tint: fieldTint)
                        }
                        .buttonStyle(.plain).help("Glimt \(version) is available")
                    }
                    MenuButton(label: "More", size: CGSize(width: 32, height: 32), tint: fieldTint, menu: { model.appMenu() })
                }
                .padding(EdgeInsets(top: 10, leading: 0, bottom: 0, trailing: Wall.side))
            }
            .overlay(alignment: .bottom) { if model.hasScreenshots { bottom.padding(.horizontal, 30).padding(.bottom, 16) } }
            .frame(width: Wall.width)
            .background(Veil())
            .clipShape(.rect(cornerRadius: Glass.radius, style: .continuous))
    }

    private var fieldTint: Color { Glass.tint(scheme) }

    @ViewBuilder private var content: some View {
        if !settings.isOn {
            Message("Glimt is off", "Turn it on to save screenshots in Pictures › Screenshots, instead of on the Desktop.\(settings.hidesThumbnail ? " Apple’s thumbnail is turned off." : "")") {
                Button("Turn On") { model.turnOn() }.glassButton(isMain: true)
            }
        } else if library.folderIsMissing {
            Message("Can’t save to \(folderName)", "The folder has been moved or deleted.", isProblem: true) {
                Button("Create Folder") { model.createFolder() }.glassButton(isMain: true)
            }
        } else if library.folderIsBlocked {
            Message("Can’t read \(folderName)", "Allow Glimt under Files & Folders in System Settings.", isProblem: true) {
                Button("Open System Settings…") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!)
                }.glassButton(isMain: true)
            }
        } else if library.shots.isEmpty {
            if library.hasLoaded {
                Message("No screenshots yet", "Press ⇧⌘4 and drag over something. It will show up here\(settings.copiesNew ? ", copied and ready to paste" : "").") {
                    Button("Move from Desktop…") { model.moveFromDesktop() }.glassButton()
                }
            }
        } else if model.wall.items.isEmpty, !model.query.isEmpty {
            Message("Nothing found for “\(model.query)”", index.remaining > 0 ? reading : "Glimt searches the text inside screenshots.") {
                Button("Clear Search") { model.query = "" }.glassButton()
            }
            .padding(.bottom, 40)
        } else {
            WallView(model: model, wall: model.wall, query: isSearch ? model.query : "", openings: model.openings,
                     reading: isSearch && index.remaining > 0 ? reading : nil, texts: index.revision)
        }
    }

    private var folderName: String {
        "\(settings.folder.deletingLastPathComponent().lastPathComponent) › \(settings.folder.lastPathComponent)"
    }

    private var reading: String {
        index.remaining == 1 ? "Still reading the text in 1 screenshot." : "Still reading the text in \(index.remaining) screenshots."
    }

    private var isSearch: Bool { !model.query.trimmingCharacters(in: .whitespaces).isEmpty }

    /// The search field, or for a while what was just done.
    private var bottom: some View {
        ZStack {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass").fontWeight(.medium).accessibilityHidden(true)
                SearchField(text: $model.query, openings: model.openings)
                if !model.query.isEmpty {
                    Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color.quiet).padding(6).contentShape(.rect) }
                        .buttonStyle(.plain).accessibilityLabel("Clear Search").help("Clear Search").padding(.trailing, -6)
                }
            }
            .opacity(model.showsUndo ? 0 : 1)
            .accessibilityHidden(model.showsUndo)
            .allowsHitTesting(!model.showsUndo)
            if model.showsUndo {
                HStack {
                    Text("Moved to Trash")
                    Spacer()
                    Button { model.undoTrash() } label: { Text("Undo").fontWeight(.semibold).padding(.horizontal, 10).frame(height: 32).contentShape(.rect) }
                        .buttonStyle(.plain).padding(.trailing, -10)
                }
            }
        }
        .font(.system(size: 14))
        .padding(.horizontal, 16)
        .frame(height: 44)
        .glass(.capsule, tint: fieldTint)
    }
}

/// The screenshots. On its own, so that scrolling doesn't touch the rest of the window.
struct WallView: View {
    let model: AppModel
    let wall: Wall
    let query: String
    let openings: Int
    let reading: String?
    /// Changes when more text has been read.
    let texts: Int
    /// How far down the owner has scrolled, in steps.
    @State private var top: CGFloat = 0

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView {
                VStack(spacing: 0) {
                    Placed(size: CGSize(width: Wall.width, height: wall.height)) {
                        ForEach(wall.headings) { heading in
                            Text(heading.title).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                                .accessibilityAddTraits(.isHeader)
                                .layoutValue(key: Placed.Frame.self, value: heading.frame)
                        }
                        ForEach(wall.items(from: top, screen: GridView.height)) { item in
                            Listening(choice: model.choice, item: item, model: model, line: query.isEmpty ? nil : model.index.line(in: item.shot, for: query))
                        }
                        Room(choice: model.choice, wall: wall, scroller: scroller)
                    }
                    .id("top")
                    .background { ScrollWatcher(model: model) }
                    .onGeometryChange(for: CGFloat.self) { (-$0.frame(in: .scrollView).minY / 300).rounded(.down) * 300 } action: { top = $0 }
                    if let reading {
                        Text(reading).font(.callout).foregroundStyle(Color.quiet).padding(.bottom, Wall.end)
                    }
                }
            }
            .scrollIndicators(.never)
            .onChange(of: openings) { _, _ in scroller.scrollTo("top", anchor: .top) }
            .onChange(of: query) { _, _ in scroller.scrollTo("top", anchor: .top) }
        }
    }
}

/// Draws a screenshot again only when something about that one has changed.
private struct Listening: View {
    @ObservedObject var choice: Choice
    let item: Wall.Item
    let model: AppModel
    let line: AttributedString?

    var body: some View {
        let isChosen = choice.id == item.id
        Tile(item: item, model: model, line: line, chosenBy: isChosen ? choice.by : nil, isCopied: choice.copied == item.id)
            .equatable()
            .layoutValue(key: Placed.Frame.self, value: item.frame)
            .zIndex(isChosen ? 1 : 0)
    }
}

/// What the arrow keys scroll to: clear of the search field, and of the heading. It is there even when the screenshot is too
/// far away to be drawn, as when a key is held down.
private struct Room: View {
    @ObservedObject var choice: Choice
    let wall: Wall
    let scroller: ScrollViewProxy

    var body: some View {
        let frame = choice.by == .keys ? wall.items.first { $0.id == choice.id }?.frame ?? .zero : .zero
        Color.clear.allowsHitTesting(false).accessibilityHidden(true).id("room " + (choice.by == .keys ? choice.id ?? "" : ""))
            .layoutValue(key: Placed.Frame.self, value: CGRect(x: frame.minX, y: frame.minY - 52, width: frame.width, height: frame.height + 52 + Wall.end))
            .onChange(of: choice.id) { _, id in if choice.by == .keys, let id { scroller.scrollTo("room " + id) } }
    }
}

/// Screenshots that pass under a still pointer while scrolling aren't pointed at. The one it ends on is.
struct ScrollWatcher: NSViewRepresentable {
    let model: AppModel
    func makeNSView(context: Context) -> Watcher { Watcher(model) }
    func updateNSView(_ view: Watcher, context: Context) {}

    final class Watcher: NSView {
        private let model: AppModel
        private var token: NSObjectProtocol?
        private var ending: DispatchWorkItem?
        private let meter = ScrollMeter.isWanted ? ScrollMeter() : nil

        init(_ model: AppModel) { self.model = model; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError() }
        deinit { if let token { NotificationCenter.default.removeObserver(token) } }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let token { NotificationCenter.default.removeObserver(token) }
            token = nil
            MouseView.isScrolling = false
            guard window != nil, let clip = enclosingScrollView?.contentView else { return }
            clip.postsBoundsChangedNotifications = true
            token = NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: clip, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.scrolled() }
            }
        }

        private func scrolled() {
            if !MouseView.isScrolling {
                MouseView.isScrolling = true
                if let clip = enclosingScrollView?.contentView { meter?.start(clip) }
                // At once: an animation here would be in the way of the first moments of the scrolling.
                var now = Transaction()
                now.disablesAnimations = true
                if model.chosenBy == .pointer { withTransaction(now) { model.choose(nil, by: .pointer) } }
            }
            meter?.moved()
            ending?.cancel()
            let work = DispatchWorkItem { [weak self] in
                self?.meter?.stop()
                MouseView.isScrolling = false
                self?.pointAgain()
            }
            ending = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
        }

        private func pointAgain() {
            guard let window, window.isVisible, let clip = enclosingScrollView?.contentView else { return }
            let pointer = window.mouseLocationOutsideOfEventStream
            guard clip.convert(clip.bounds, to: nil).contains(pointer) else { return }
            func find(_ view: NSView) -> MouseView? {
                if let view = view as? MouseView { return view.convert(view.bounds, to: nil).contains(pointer) ? view : nil }
                for next in view.subviews { if let found = find(next) { return found } }
                return nil
            }
            find(clip)?.point()
        }
    }
}

/// Puts each view in its own frame.
struct Placed: Layout {
    struct Frame: LayoutValueKey { static let defaultValue = CGRect.zero }
    let size: CGSize
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { size }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            let frame = view[Frame.self]
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
}

/// An empty or failed state: what happened, and the button that helps.
struct Message<Actions: View>: View {
    let title: String, detail: String, isProblem: Bool
    @ViewBuilder let actions: Actions
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    init(_ title: String, _ detail: String, isProblem: Bool = false, @ViewBuilder actions: () -> Actions) {
        (self.title, self.detail, self.isProblem, self.actions) = (title, detail, isProblem, actions())
    }

    private var problem: Color {
        switch (scheme, contrast) {
        case (.dark, .increased): Color(red: 1, green: 0.722, blue: 0.686)
        case (.dark, _): Color(red: 1, green: 0.545, blue: 0.494)
        case (_, .increased): Color(red: 0.549, green: 0.110, blue: 0.063)
        default: Color(red: 0.706, green: 0.184, blue: 0.129)
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.title2.weight(.semibold)).foregroundStyle(isProblem ? AnyShapeStyle(problem) : AnyShapeStyle(.primary))
            Text(detail).foregroundStyle(Color.quiet).lineSpacing(2)
            actions.controlSize(.large).padding(.top, 12)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 300)
    }
}

struct Tile: View, Equatable {
    let item: Wall.Item
    let model: AppModel
    let line: AttributedString?
    let chosenBy: Choice.Chooser?
    let isCopied: Bool

    nonisolated static func == (a: Tile, b: Tile) -> Bool {
        a.item == b.item && a.line == b.line && a.chosenBy == b.chosenBy && a.isCopied == b.isCopied
    }

    @State private var loaded: Thumbnail?
    @Environment(\.accessibilityReduceMotion) private var isStill

    private var shot: Shot { item.shot }
    private var corner: CGFloat { item.isBig ? 18 : 12 }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: corner, style: .continuous) }
    private var pixels: Int { Thumbnails.pixels(for: item.image) }
    private var isLifted: Bool { !item.isBig && (chosenBy == .pointer || chosenBy == .keys) }
    /// Too low for the time to be over the buttons, so it goes beside them.
    private var isLow: Bool { item.box.height < 74 }
    private var hasButtons: Bool { isCopied || chosenBy == .pointer || chosenBy == .keys }

    var body: some View {
        let thumbnail = loaded ?? model.thumbnails.cached(shot, pixels: pixels)
        VStack(alignment: .leading, spacing: 0) {
            picture(thumbnail?.image)
                .overlay { if chosenBy == .keys || chosenBy == .search { shape.inset(by: -4).stroke(Color(nsColor: .labelColor), lineWidth: 2.5) } }
                .background {
                    SoftShadow(corner: corner, blur: 4, down: 2, strength: 0.14)
                    if isLifted { SoftShadow(corner: corner, blur: 14, down: 9, strength: 0.28).transition(.opacity) }
                }
                .scaleEffect(isLifted && !isStill ? 1.03 : 1)
                .offset(y: isLifted && !isStill ? -3 : 0)
                .animation(isStill || MouseView.isScrolling ? nil : .spring(duration: 0.25, bounce: 0.3), value: isLifted)
                .overlay { MouseArea(shot: shot, picture: thumbnail?.image, model: model) }
                .overlay(alignment: .bottomLeading) {
                    Group {
                        if hasButtons { PictureButtons(shot: shot, isBig: item.isBig, isCopied: isCopied, model: model) }
                        else if let duration = thumbnail?.duration { OnPicture(duration, isBig: false).monospacedDigit() }
                    }
                    .padding(item.isBig ? 12 : 8)
                    .transition(.opacity)
                }
                .overlay(alignment: isLow ? .bottomTrailing : .topTrailing) {
                    if hasButtons, !isLow || item.box.width > 220 {
                        TimeLabel(texts: ShotSection.label(shot, underHeading: !item.isBig && line == nil))
                            .frame(maxWidth: item.box.width - (isLow ? 120 : 16), alignment: .trailing)
                            .padding(item.isBig ? 12 : 8).allowsHitTesting(false).transition(.opacity)
                    }
                }
                .animation(isStill || MouseView.isScrolling ? nil : .easeOut(duration: 0.12), value: hasButtons)
            if let line {
                Text(line).font(.callout).foregroundStyle(Color.quiet).lineLimit(1).padding(.horizontal, 4)
                    .frame(height: Wall.lineHeight, alignment: .bottom)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .task(id: "\(shot.key) \(pixels)") { loaded = await model.thumbnails.load(shot, pixels: pixels) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(chosenBy != nil ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.copy(shot) }
        .accessibilityAction(named: shot.isRecording ? "Open" : "Mark Up") { model.edit(shot) }
        .accessibilityAction(named: "Show in Finder") { model.reveal(shot) }
        .accessibilityAction(named: "Move to Trash") { model.trash(shot) }
    }

    private func picture(_ image: CGImage?) -> some View {
        // Cut from the bottom and the right, or in the middle of a plate if it is tiny.
        let place = Alignment(horizontal: item.image.width > item.box.width ? .leading : .center, vertical: item.image.height > item.box.height ? .top : .center)
        return ZStack(alignment: place) {
            Rectangle().fill(.quaternary)
            if let image {
                Image(decorative: image, scale: 1).resizable().interpolation(.high).frame(width: item.image.width, height: item.image.height)
            }
        }
        .frame(width: item.box.width, height: item.box.height, alignment: place)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color(nsColor: .separatorColor)) }
    }

    private var spoken: String {
        let words = model.index.firstWords(in: shot)
        return "\(shot.isRecording ? "Recording" : "Screenshot"), \(ShotSection.when(shot))" + (words.isEmpty ? "" : ", \(words)")
    }
}

/// What can be done with the screenshot that is pointed at.
struct PictureButtons: View {
    let shot: Shot
    let isBig: Bool, isCopied: Bool
    let model: AppModel

    var body: some View {
        HStack(spacing: isBig ? 8 : 6) {
            if isCopied {
                OnPicture("Copied", isBig: isBig)
            } else {
                Button { model.copy(shot) } label: { OnPicture("Copy", isBig: isBig, isMain: true) }
                if isBig { Button { model.edit(shot) } label: { OnPicture(shot.isRecording ? "Open" : "Mark Up", isBig: true) } }
                MenuButton(label: "More", size: isBig ? CGSize(width: 40, height: 34) : CGSize(width: 32, height: 26),
                           isOnPicture: true, menu: { model.menu(for: shot) })
            }
        }
        .buttonStyle(.plain)
    }
}

/// A label on top of a screenshot. The same in light and dark, because the screenshot is.
struct OnPicture: View {
    static let ink = Color(white: 0.09).opacity(0.8)
    let text: String
    let isBig: Bool, isMain: Bool
    init(_ text: String, isBig: Bool, isMain: Bool = false) { (self.text, self.isBig, self.isMain) = (text, isBig, isMain) }

    var body: some View {
        let label = Text(text).font(isBig ? .body.weight(.semibold) : .callout.weight(.semibold)).fixedSize()
            .padding(.horizontal, isBig ? 16 : 11).frame(height: isBig ? 34 : 26).contentShape(.capsule)
        if isMain {
            label.foregroundStyle(Color(white: 0.11)).background(.white, in: .capsule)
                .overlay { Capsule().strokeBorder(.black.opacity(0.12)) }.shadow(color: .black.opacity(0.3), radius: 6, y: 2)
        } else {
            label.foregroundStyle(.white).onPicture()
        }
    }
}

extension View {
    /// Plain and dark, not glass: it comes and goes with the pointer, and glass is so slow to make that scrolling stutters.
    func onPicture() -> some View {
        background(OnPicture.ink, in: .capsule).overlay { Capsule().strokeBorder(.white.opacity(0.22)) }
    }
}

/// When it was taken: the longest text that fits.
struct TimeLabel: View {
    let texts: [String]
    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(texts, id: \.self) { text in
                Text(text).font(.callout.weight(.medium)).monospacedDigit().foregroundStyle(.white).fixedSize()
                    .padding(.horizontal, 9).frame(height: 22)
            }
        }
        .onPicture()
    }
}

/// A "···" that opens one of macOS's own menus.
struct MenuButton: View {
    let label: String
    let size: CGSize
    var tint: Color = .clear
    var isOnPicture = false
    let menu: () -> NSMenu

    var body: some View {
        Button {
            menu().popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        } label: {
            let dots = Image(systemName: "ellipsis").font(.system(size: 13, weight: .bold))
                .frame(width: size.width, height: size.height).contentShape(.capsule)
            if isOnPicture { dots.foregroundStyle(.white).onPicture() } else { dots.foregroundStyle(.primary).glass(.capsule, tint: tint) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }
}

/// Only the text. The glass around it is drawn by the window.
struct SearchField: NSViewRepresentable {
    @Binding var text: String
    let openings: Int

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.placeholderAttributedString = NSAttributedString(string: "Search text in screenshots", attributes: [
            .foregroundColor: NSColor.quiet, .font: NSFont.systemFont(ofSize: 14),
        ])
        field.delegate = context.coordinator
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none // It always has the keyboard. The ring is for the chosen screenshot.
        field.font = .systemFont(ofSize: 14)
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.setAccessibilitySubrole(.searchField)
        field.setAccessibilityLabel("Search text in screenshots")
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
        if context.coordinator.openings != openings {
            context.coordinator.openings = openings
            DispatchQueue.main.async { field.window?.makeFirstResponder(field) }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: SearchField
        var openings = -1
        init(_ parent: SearchField) { self.parent = parent }
        func controlTextDidChange(_ note: Notification) {
            if let field = note.object as? NSTextField { parent.text = field.stringValue }
        }
    }
}

/// Pointing, clicking, double-clicking, right-clicking and dragging out.
struct MouseArea: NSViewRepresentable {
    let shot: Shot
    let picture: CGImage?
    let model: AppModel

    func makeNSView(context: Context) -> MouseView { MouseView() }
    func updateNSView(_ view: MouseView, context: Context) { (view.shot, view.picture, view.model) = (shot, picture, model) }
}

final class MouseView: NSView, NSDraggingSource {
    var shot: Shot?
    var picture: CGImage?
    weak var model: AppModel?
    private var pressedAt: NSPoint?
    /// Where the pointer was when a key moved the ring. Scrolling under a still pointer isn't pointing.
    static var stillAt: NSPoint?
    static var isScrolling = false

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { point() }
    override func mouseMoved(with event: NSEvent) { point() }
    override func mouseExited(with event: NSEvent) {
        if let model, model.chosen == shot?.id, model.chosenBy == .pointer { model.choose(nil, by: .pointer) }
    }

    fileprivate func point() {
        guard let model, let shot, !Self.isScrolling, NSEvent.mouseLocation != Self.stillAt else { return }
        Self.stillAt = nil
        model.choose(shot.id, by: .pointer)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) { pressedAt = event.locationInWindow }

    override func mouseUp(with event: NSEvent) {
        guard pressedAt != nil, let shot, let model else { return }
        pressedAt = nil
        if event.clickCount == 1 { model.copy(shot) } else if event.clickCount == 2 { model.edit(shot) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = pressedAt, let shot, let picture else { return }
        guard hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) >= 3 else { return }
        pressedAt = nil
        let scale = min(160 / CGFloat(picture.width), 120 / CGFloat(picture.height))
        let size = NSSize(width: CGFloat(picture.width) * scale, height: CGFloat(picture.height) * scale)
        let image = NSImage(size: size, flipped: false) { rect in
            NSImage(cgImage: picture, size: size).draw(in: rect, from: .zero, operation: .copy, fraction: 0.8)
            return true
        }
        let at = convert(event.locationInWindow, from: nil)
        let item = NSDraggingItem(pasteboardWriter: shot.url as NSURL)
        item.setDraggingFrame(NSRect(x: at.x - size.width / 2, y: at.y - size.height / 2, width: size.width, height: size.height), contents: image)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    /// Always a copy: the original stays where it is.
    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt point: NSPoint, operation: NSDragOperation) {
        model?.dragEnded(accepted: !operation.isEmpty)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let shot, let model else { return nil }
        return model.menu(for: shot)
    }
}
