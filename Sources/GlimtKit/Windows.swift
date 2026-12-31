import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var library: Library
    @ObservedObject var settings: ScreenshotSettings
    @ObservedObject var updates: Updates
    @ObservedObject var hotKey: HotKey

    init(model: AppModel, hotKey: HotKey) {
        (self.model, library, settings, updates, self.hotKey) = (model, model.library, model.settings, model.updates, hotKey)
    }

    private func cleanUp<Value>(_ part: WritableKeyPath<CleanUp, Value>) -> Binding<Value> {
        Binding { model.cleanUp[keyPath: part] } set: { value in
            var new = model.cleanUp
            new[keyPath: part] = value
            model.choose(new)
        }
    }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding { settings.isOn } set: { $0 ? model.turnOn() : settings.turnOff() }) {
                    Text("Save screenshots in Pictures › Screenshots")
                    Text("Turning this off puts macOS’s own settings back as they were.")
                }
                if settings.isOn, !settings.savesInOwnFolder {
                    LabeledContent {
                        Button("Use Pictures › Screenshots") { model.useOwnFolder() }.glassButton()
                    } label: {
                        Text("macOS save location")
                        Text(settings.isLocationUnset ? "Currently saving to the Desktop." : "Currently saving to \(settings.folder.lastPathComponent).")
                    }
                }
                Toggle("Copy new screenshots", isOn: $settings.copiesNew).disabled(!settings.isOn)
                Toggle(isOn: Binding { settings.hidesThumbnail } set: { settings.setHidesThumbnail($0) }) {
                    Text("Hide Apple’s thumbnail in the corner")
                    Text("If it is shown, a screenshot comes to Glimt a few seconds later, when the thumbnail has gone.")
                }.disabled(!settings.isOn)
                Toggle("Open at login", isOn: Binding { model.opensAtLogin } set: { model.opensAtLogin = $0 })
            }
            Section {
                LabeledContent {
                    ShortcutRecorder(hotKey: hotKey)
                } label: {
                    Text("Shortcut")
                    if let problem = hotKey.problem { Text(problem) }
                }
                LabeledContent("Screenshots on the Desktop") {
                    Button("Move from Desktop…") { model.moveFromDesktop() }.glassButton().disabled(!settings.isOn)
                }
            }
            // Always here, so that the window doesn't change its height when Glimt is turned on.
            Section {
                LabeledContent {
                    Text(settings.isOn ? library.shots.size : "–")
                } label: {
                    Text("Space used")
                    Text(settings.isOn ? library.shots.summary : "Glimt is off")
                }
                Picker(selection: cleanUp(\.months)) {
                    Text("Never").tag(Int?.none)
                    ForEach(CleanUp.ages, id: \.self) { Text("After \(CleanUp.age($0))").tag(Int?.some($0)) }
                } label: {
                    Text("Move old ones to the Trash")
                    Text("Glimt then does it by itself. They stay in the Trash until you empty it.")
                }.disabled(!settings.isOn || !library.isReadable && model.cleanUp.months == nil) // Never can always be chosen.
                Toggle("Only recordings", isOn: cleanUp(\.onlyRecordings)).disabled(!settings.isOn || !library.isReadable)
            }
            if updates.isAvailable {
                Section {
                    Toggle(isOn: $updates.checksAutomatically) {
                        Text("Check for updates automatically")
                        Text("Once a day, Glimt asks GitHub for the newest version. GitHub sees your IP address, as when you open a web page. Nothing else about you or your screenshots is sent.")
                    }
                    LabeledContent("Glimt \(updates.version)") {
                        Button(updates.title) { updates.check() }.glassButton()
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .toggleStyle(.checkbox) // A switch in ink looks the same on and off.
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct WelcomeView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var settings: ScreenshotSettings
    @ObservedObject var updates: Updates
    let shortcut: String
    let icon: NSImage
    let close: () -> Void
    @State private var openAtLogin = true
    @State private var first: Thumbnail?
    @State private var hasTaken = false

    /// The tests have an icon of their own, because GitHub's Macs never answer when they are asked for the app's.
    init(model: AppModel, shortcut: String, icon: NSImage = NSApp.applicationIconImage, close: @escaping () -> Void) {
        (self.model, settings, updates, self.shortcut, self.icon, self.close) = (model, model.settings, model.updates, shortcut, icon, close)
    }

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: icon).resizable().frame(width: 84, height: 84).accessibilityHidden(true)
            if !settings.isOn { ask } else if hasTaken { done } else { tryIt }
        }
        .multilineTextAlignment(.center)
        .padding(EdgeInsets(top: 28, leading: 36, bottom: 28, trailing: 36))
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .onReceive(model.library.$shots) { shots in
            guard settings.isOn, !hasTaken, let newest = shots.first, newest.created > opened else { return }
            Task { first = await model.thumbnails.load(newest); hasTaken = true }
        }
    }

    private let opened = Date()

    @ViewBuilder private var ask: some View {
        heading("Every screenshot, one click away", "Glimt keeps your screenshots in the menu bar and copies each new one, ready to paste.")
        VStack(alignment: .leading, spacing: 8) {
            Text("Turning it on changes two macOS settings:").foregroundStyle(Color.quiet)
            Label("Screenshots are saved in Pictures › Screenshots, not on the Desktop", systemImage: "folder")
            Label("Apple’s thumbnail in the corner is turned off", systemImage: "rectangle.bottomthird.inset.filled")
            Text("You can put both back in Glimt’s settings.").foregroundStyle(Color.quiet)
        }
        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 18)
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Open at login", isOn: $openAtLogin)
            if updates.isAvailable {
                Toggle(isOn: $updates.checksAutomatically) {
                    Text("Check for updates")
                    Text("Asks GitHub once a day. Your screenshots never leave your Mac.").font(.callout).foregroundStyle(Color.quiet)
                }
            }
        }
        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 18)
        HStack(spacing: 10) {
            Button("Not Now", action: close).glassButton()
            Button("Turn On") {
                model.turnOn()
                if settings.isOn, openAtLogin { model.opensAtLogin = true }
            }.glassButton(isMain: true).keyboardShortcut(.defaultAction)
        }.controlSize(.large).padding(.top, 18)
    }

    @ViewBuilder private var tryIt: some View {
        heading("Take a screenshot", "Press ⇧⌘4 and drag over something.")
        Button("Skip", action: close).glassButton().controlSize(.large).padding(.top, 20)
    }

    @ViewBuilder private var done: some View {
        if let first {
            Image(decorative: first.image, scale: 1).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: 240, maxHeight: 150)
                .clipShape(.rect(cornerRadius: 12, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color(nsColor: .separatorColor)) }
                .padding(.top, 14)
        }
        heading("Copied and saved", "Paste it anywhere with ⌘V. To see them all, click the eye in the menu bar or press \(shortcut).")
        Button("Done", action: close).glassButton(isMain: true).keyboardShortcut(.defaultAction).controlSize(.large).padding(.top, 20)
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text(detail).foregroundStyle(Color.quiet)
        }.padding(.top, 14)
    }
}
