import SwiftUI
import AppKit
import Observation
import MissionCore

// MARK: - Desk Theme, live (shared file)
// The same file lives in Mission Control Widget, Smart Corner, Desk Drawer, Horizon Strip and Dock Tab (only the import differs).
// Views read ThemeLive.shared (through Dusk.amber and friends), so SwiftUI redraws them as soon as the theme changes.
//
// Folder icons: the look the folders should show is stored as "iconsWanted". Any add-on can catch the folders up
// to it, one folder at a time on the main thread (so nothing freezes), and a lock file makes sure only one add-on
// does it at once. An add-on that can't reach a folder (no permission yet) leaves it for the others.

@Observable
final class ThemeLive {
    static let shared = ThemeLive()

    private(set) var choice: DeskThemeChoice
    private(set) var wallpaperFollows: Bool
    private(set) var iconsFollow: Bool
    private(set) var plainFolders: Bool

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    /// True while showing a preview look for review pictures: never touches the Mac.
    @ObservationIgnored private var isPreview = false
    /// The look another add-on just announced. Preferences can arrive late, so for a few seconds this wins over them.
    @ObservationIgnored private var announced: (choice: DeskThemeChoice, at: Date)?
    @ObservationIgnored private var catchUpPending = false
    /// Set by Desk Drawer: it also finishes icon changes the other add-ons couldn't (it already has access
    /// to your Desktop and drives, so this never makes the others ask for permission).
    @ObservationIgnored var helpsOthers = false

    private init() {
        defaults = UserDefaults(suiteName: DeskTheme.suiteName) ?? .standard
        choice = DeskTheme.read(defaults)
        wallpaperFollows = DeskTheme.wallpaperFollows(defaults)
        iconsFollow = DeskTheme.iconsFollow(defaults)
        plainFolders = DeskTheme.plainFolders(defaults)
        // Review pictures can show any look without changing anything: DESK_THEME_PREVIEW=rose-gold/deco
        if let preview = ProcessInfo.processInfo.environment["DESK_THEME_PREVIEW"] {
            let parts = preview.split(separator: "/").map(String.init)
            choice = DeskTheme.choice(colour: parts.first, pattern: parts.count > 1 ? parts[1] : nil)
            isPreview = true
            return
        }
        let centre = DistributedNotificationCenter.default()
        observers.append(centre.addObserver(forName: Notification.Name(DeskTheme.changedNotification), object: nil, queue: .main) { [weak self] note in
            guard let self else { return }
            if let c = DeskTheme.choice(fromNotificationObject: note.object as? String) {
                self.announced = (c, Date())
            } else {
                self.announced = nil      // a toggle changed, not the look: preferences are the truth
            }
            self.reload()
            // Preferences can reach this app a moment after the notification, so look again.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.reload() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in self?.reload() }
            // The helper add-on (Desk Drawer, which can already reach your Desktop and drives) finishes any
            // folders the add-on that made the change couldn't reach. Once soon, and once more in case
            // preferences were slow to arrive.
            if self.helpsOthers {
                self.scheduleCatchUp(after: 1.5 + Double.random(in: 0...1.0))
                DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in self?.catchUpIcons() }
            }
        })
        // A screensaver installed after a theme was chosen still gets told the colour.
        if DeskTheme.hasChosen(defaults) { ThemeApply.writeSaverFile(for: choice) }
    }

    var accent: Color { Color(theme: choice.colour.accent) }
    var accentDim: Color { Color(theme: choice.colour.accentDim) }
    var accentDeep: Color { Color(theme: choice.colour.accentDeep) }

    /// Re-reads the shared choice (another add-on changed it).
    func reload() {
        var c = DeskTheme.read(defaults)
        if let a = announced {
            let fresh = Date().timeIntervalSince(a.at) < 3
            if fresh, c != a.choice {
                c = a.choice            // preferences haven't caught up yet
            } else {
                announced = nil
            }
        }
        if c != choice { choice = c }
        let w = DeskTheme.wallpaperFollows(defaults)
        if w != wallpaperFollows { wallpaperFollows = w }
        let i = DeskTheme.iconsFollow(defaults)
        if i != iconsFollow { iconsFollow = i }
        let p = DeskTheme.plainFolders(defaults)
        if p != plainFolders { plainFolders = p }
    }

    /// Picks a colour, pattern or design for every add-on, then changes the wallpaper, screensaver and folder icons to match.
    func choose(colour: ThemeColour? = nil, pattern: ThemePattern? = nil) {
        guard !isPreview else { return }
        reload()   // another add-on may have changed the other half of the choice
        let new = DeskTheme.combine(choice, colour: colour, pattern: pattern, lastClassic: DeskTheme.lastClassic(defaults))
        let firstTime = !DeskTheme.hasChosen(defaults)
        guard new != choice || firstTime || DeskTheme.storedDiffers(from: new, in: defaults) else { return }
        DeskTheme.write(new, to: defaults)
        choice = new
        announced = nil
        if wallpaperFollows { ThemeApply.setWallpaper(for: new, defaults: defaults) }
        ThemeApply.writeSaverFile(for: new)
        if iconsFollow { DeskTheme.setIconsWanted(DeskTheme.iconChoice(for: new, plain: plainFolders), in: defaults) }
        defaults.synchronize()
        ThemeApply.announce(DeskTheme.changedNotification, choice: new)
        // Let the new colours paint first; the icons follow one folder at a time.
        if iconsFollow {
            let d = defaults
            DispatchQueue.main.async { IconJob.run(defaults: d) }
        }
    }

    func setWallpaperFollows(_ on: Bool) {
        guard !isPreview else { return }
        reload()
        defaults.set(on, forKey: DeskTheme.Key.wallpaperFollows)
        wallpaperFollows = on
        if on, DeskTheme.hasChosen(defaults) { ThemeApply.setWallpaper(for: choice, defaults: defaults) }
        defaults.synchronize()
        ThemeApply.announce(DeskTheme.changedNotification)
    }

    func setIconsFollow(_ on: Bool) {
        guard !isPreview else { return }
        reload()
        defaults.set(on, forKey: DeskTheme.Key.iconsFollow)
        iconsFollow = on
        if on, DeskTheme.hasChosen(defaults) {
            DeskTheme.setIconsWanted(DeskTheme.iconChoice(for: choice, plain: plainFolders), in: defaults)
        }
        defaults.synchronize()
        ThemeApply.announce(DeskTheme.changedNotification)
        if on { IconJob.run(defaults: defaults) }
    }

    /// Plain folders (and SSD) in the theme's colour, whatever the pattern.
    func setPlainFolders(_ on: Bool) {
        guard !isPreview else { return }
        reload()
        defaults.set(on, forKey: DeskTheme.Key.plainFolders)
        plainFolders = on
        if iconsFollow, DeskTheme.hasChosen(defaults) {
            DeskTheme.setIconsWanted(DeskTheme.iconChoice(for: choice, plain: on), in: defaults)
        }
        defaults.synchronize()
        ThemeApply.announce(DeskTheme.changedNotification)
        if iconsFollow { IconJob.run(defaults: defaults) }
    }

    /// Amber Dusk with Gold Lines and your original (patterned) folders, in one go.
    func originalLook() {
        guard !isPreview else { return }
        if plainFolders {
            defaults.set(false, forKey: DeskTheme.Key.plainFolders)
            plainFolders = false
        }
        choose(colour: .amberDusk, pattern: .goldLines)
        // Already on that look: still make sure the folders go back to the originals.
        if iconsFollow, DeskTheme.hasChosen(defaults), DeskTheme.iconsWanted(defaults) != .standard {
            DeskTheme.setIconsWanted(.standard, in: defaults)
            defaults.synchronize()
            ThemeApply.announce(DeskTheme.changedNotification)
            IconJob.run(defaults: defaults)
        }
    }

    /// Puts your original gold icons back on every folder in the list (and stops them following the theme).
    /// A drive that's unplugged now gets its original icon back when it's plugged in.
    func putBackOriginalIcons() {
        guard !isPreview, DeskTheme.hasChosen(defaults) else { return }   // before any theme the icons are your originals
        reload()
        defaults.set(false, forKey: DeskTheme.Key.iconsFollow)
        iconsFollow = false
        DeskTheme.setIconsWanted(.standard, in: defaults)
        defaults.synchronize()
        ThemeApply.announce(DeskTheme.changedNotification)
        IconJob.run(defaults: defaults)
    }

    /// Puts back the wallpaper you had before the first theme change (and stops the wallpaper following the theme).
    func putBackOriginalWallpaper() {
        guard !isPreview, DeskTheme.hasChosen(defaults) else { return }
        reload()
        // Only stop following once your old wallpaper is actually back.
        guard ThemeApply.setOriginalWallpaper(defaults: defaults) else { return }
        defaults.set(false, forKey: DeskTheme.Key.wallpaperFollows)
        wallpaperFollows = false
        defaults.synchronize()
        ThemeApply.announce(DeskTheme.changedNotification)
    }

    /// Catches up folders the last change couldn't reach (such as the SSD when it was unplugged). Safe to call often.
    func catchUpIcons() {
        guard !isPreview, DeskTheme.hasChosen(defaults) else { return }
        // Earlier versions didn't store the wanted look: work it out once.
        if DeskTheme.iconsWanted(defaults) == nil {
            if iconsFollow {
                DeskTheme.setIconsWanted(DeskTheme.iconChoice(for: choice, plain: plainFolders), in: defaults)
            } else {
                // Not following: if every folder already shows your originals, a Put Back was done before.
                let applied = defaults.dictionary(forKey: DeskTheme.Key.appliedIcons) as? [String: String] ?? [:]
                if !applied.isEmpty, applied.values.allSatisfy({ $0 == DeskThemeChoice.standard.key }) {
                    DeskTheme.setIconsWanted(.standard, in: defaults)
                }
            }
        }
        IconJob.run(defaults: defaults)
    }

    private func scheduleCatchUp(after seconds: Double) {
        guard !isPreview, !catchUpPending else { return }
        catchUpPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            self?.catchUpPending = false
            self?.catchUpIcons()
        }
    }

    /// The icon the listed folder or drive at this path should show now (for drawing it inside an add-on), or nil.
    /// Only once Finder has really been given it, so the drawer never hides a failed change.
    func themedIcon(forPath path: String) -> NSImage? {
        guard DeskTheme.hasChosen(defaults), let wanted = DeskTheme.iconsWanted(defaults) else { return nil }
        let home = ThemeApply.home
        let want = URL(fileURLWithPath: path).standardizedFileURL.path
        guard let t = ThemeApply.targets().first(where: { DeskTheme.expand($0.path, home: home).standardizedFileURL.path == want })
        else { return nil }
        let applied = defaults.dictionary(forKey: DeskTheme.Key.appliedIcons) as? [String: String] ?? [:]
        guard applied[t.path] == wanted.key else { return nil }
        return cachedImage(DeskTheme.iconURL(named: t.icon, for: wanted, home: home))
    }

    /// A named icon ("ssd") in the look the folders should show now, or nil before any theme is chosen.
    func themedIcon(named icon: String) -> NSImage? {
        guard DeskTheme.hasChosen(defaults), let wanted = DeskTheme.iconsWanted(defaults) else { return nil }
        return cachedImage(DeskTheme.iconURL(named: icon, for: wanted, home: ThemeApply.home))
    }

    @ObservationIgnored private var imageCache: [URL: NSImage] = [:]

    private func cachedImage(_ url: URL) -> NSImage? {
        if let i = imageCache[url] { return i }
        guard let i = NSImage(contentsOf: url) else { return nil }
        if imageCache.count > 40 { imageCache.removeAll() }
        imageCache[url] = i
        return i
    }
}

extension Color {
    init(theme c: ThemeRGB) { self.init(red: c.r, green: c.g, blue: c.b) }
}

/// Right-click > Theme. The same menu in every add-on; a tick shows the current colour and pattern, or the current design.
struct ThemeMenu: View {
    private var theme: ThemeLive { ThemeLive.shared }

    var body: some View {
        Menu("Theme") {
            Section("Colour") {
                ForEach(ThemeColour.classic, id: \.self) { c in
                    Toggle(c.title, isOn: Binding(get: { theme.choice.colour == c }, set: { _ in theme.choose(colour: c) }))
                }
            }
            Section("Pattern") {
                ForEach(ThemePattern.classic, id: \.self) { p in
                    Toggle(p.title, isOn: Binding(get: { theme.choice.pattern == p }, set: { _ in theme.choose(pattern: p) }))
                }
            }
            Section("Designs") {
                ForEach(ThemePattern.designs, id: \.self) { p in
                    Toggle(p.title, isOn: Binding(get: { theme.choice.pattern == p }, set: { _ in theme.choose(pattern: p) }))
                }
            }
            Divider()
            Button("Original Amber Dusk Look") { theme.originalLook() }
            Divider()
            Toggle("Wallpaper Follows Theme", isOn: Binding(get: { theme.wallpaperFollows }, set: { theme.setWallpaperFollows($0) }))
            Toggle("Folder Icons Follow Theme", isOn: Binding(get: { theme.iconsFollow }, set: { theme.setIconsFollow($0) }))
            Toggle("Plain Folders", isOn: Binding(get: { theme.plainFolders }, set: { theme.setPlainFolders($0) }))
            Divider()
            Button("Put Back My Original Folder Icons") { theme.putBackOriginalIcons() }
            Button("Put Back My Original Wallpaper") { theme.putBackOriginalWallpaper() }
        }
    }
}

/// Changes the folder icons to the wanted look, one folder per main-thread turn, so the app never freezes.
/// Only one add-on at a time does this (a lock file). The one doing it keeps going until the folders match the
/// latest wanted look, so a quick second pick from another add-on is never lost. Main thread only.
enum IconJob {
    private static var running = false
    private static var lockFD: Int32 = -1
    private static var retryScheduled = false
    private static var waitingSince: Date?

    static func run(defaults: UserDefaults) {
        guard !running else { return }       // the job already running re-checks the wanted look as it goes
        defaults.synchronize()               // pick up what another add-on just wrote
        guard DeskTheme.hasChosen(defaults), let wanted = DeskTheme.iconsWanted(defaults) else { return }
        let todo = reachable(pending(defaults, wanted))
        guard !todo.isEmpty else { waitingSince = nil; return }
        guard takeLock() else {
            // Another add-on is changing icons. Look again shortly (one retry chain, for up to two minutes),
            // in case it can't reach some folders.
            let since = waitingSince ?? Date()
            waitingSince = since
            if !retryScheduled, Date().timeIntervalSince(since) < 120 {
                retryScheduled = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                    retryScheduled = false
                    run(defaults: defaults)
                }
            } else if Date().timeIntervalSince(since) >= 120 {
                waitingSince = nil
            }
            return
        }
        waitingSince = nil
        running = true
        step(defaults: defaults, wanted: wanted, todo: todo, changed: false)
    }

    private static func step(defaults: UserDefaults, wanted: DeskThemeChoice, todo: [ThemeIconTarget], changed: Bool) {
        // A newer look was picked meanwhile: start again from that one.
        if let now = DeskTheme.iconsWanted(defaults), now != wanted {
            let rest = reachable(pending(defaults, now))
            if rest.isEmpty {
                if changed { ThemeApply.announce(DeskTheme.iconsChangedNotification) }
                finish()
            } else {
                DispatchQueue.main.async { step(defaults: defaults, wanted: now, todo: rest, changed: changed) }
            }
            return
        }
        guard let t = todo.first else {
            if changed { ThemeApply.announce(DeskTheme.iconsChangedNotification) }
            finish()
            return
        }
        let ok = ThemeApply.applyIcon(t, look: wanted)
        if ok {
            // Read the list fresh, so nothing another add-on wrote is lost.
            var applied = defaults.dictionary(forKey: DeskTheme.Key.appliedIcons) as? [String: String] ?? [:]
            applied[t.path] = wanted.key
            defaults.set(applied, forKey: DeskTheme.Key.appliedIcons)
        }
        let rest = Array(todo.dropFirst())
        DispatchQueue.main.async { step(defaults: defaults, wanted: wanted, todo: rest, changed: changed || ok) }
    }

    private static func finish() {
        running = false
        releaseLock()
    }

    private static func pending(_ defaults: UserDefaults, _ wanted: DeskThemeChoice) -> [ThemeIconTarget] {
        let applied = defaults.dictionary(forKey: DeskTheme.Key.appliedIcons) as? [String: String] ?? [:]
        return DeskTheme.pending(ThemeApply.targets(), applied: applied, choice: wanted)
    }

    /// Only folders this app can see right now (plugged in, and with access).
    private static func reachable(_ targets: [ThemeIconTarget]) -> [ThemeIconTarget] {
        targets.filter { ThemeApply.canChange(DeskTheme.expand($0.path, home: ThemeApply.home)) }
    }

    private static func takeLock() -> Bool {
        let url = DeskTheme.iconsLockURL(home: ThemeApply.home)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let fd = open(url.path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else { return true }    // can't make a lock file: carry on rather than never changing icons
        if flock(fd, LOCK_EX | LOCK_NB) != 0 { close(fd); return false }
        lockFD = fd
        return true
    }

    private static func releaseLock() {
        guard lockFD >= 0 else { return }
        flock(lockFD, LOCK_UN)
        close(lockFD)
        lockFD = -1
    }
}

/// The parts that change the Mac: wallpaper, screensaver file and folder icons.
enum ThemeApply {
    /// The real home folder (these apps aren't sandboxed).
    static var home: URL { URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true) }

    /// Tells the other add-ons. The new look travels with the notification, so they needn't wait for preferences.
    static func announce(_ name: String, choice: DeskThemeChoice? = nil) {
        DistributedNotificationCenter.default().postNotificationName(Notification.Name(name), object: choice?.key,
                                                                     userInfo: nil, deliverImmediately: true)
    }

    /// The folder list (folders.json).
    static func targets() -> [ThemeIconTarget] {
        guard let data = try? Data(contentsOf: DeskTheme.folderListURL(home: home)) else { return [] }
        return DeskTheme.targets(fromJSON: data)
    }

    /// Sets the matching wallpaper on every screen. Missing file: leaves the wallpaper alone and notes it in the log.
    static func setWallpaper(for c: DeskThemeChoice, defaults: UserDefaults) {
        let url = DeskTheme.wallpaperURL(for: c, home: home)
        guard FileManager.default.fileExists(atPath: url.path) else {
            NSLog("Desk Theme: wallpaper missing: %@", url.path)
            return
        }
        // Remember the wallpaper you had before the first change, so it can always be put back.
        if defaults.string(forKey: DeskTheme.Key.originalWallpaperPath) == nil, let s = NSScreen.main,
           let old = NSWorkspace.shared.desktopImageURL(for: s) {
            defaults.set(old.path, forKey: DeskTheme.Key.originalWallpaperPath)
        }
        if setOnAllScreens(url) { defaults.set(url.path, forKey: DeskTheme.Key.wallpaperPath) }
    }

    /// Puts back the wallpaper you had before the first theme change, if it's still there.
    @discardableResult
    static func setOriginalWallpaper(defaults: UserDefaults) -> Bool {
        guard let path = defaults.string(forKey: DeskTheme.Key.originalWallpaperPath),
              FileManager.default.fileExists(atPath: path) else {
            NSLog("Desk Theme: no original wallpaper saved, or it has moved")
            return false
        }
        let url = URL(fileURLWithPath: path)
        guard setOnAllScreens(url) else { return false }
        defaults.set(url.path, forKey: DeskTheme.Key.wallpaperPath)
        return true
    }

    /// True if every screen took the picture.
    @discardableResult
    static func setOnAllScreens(_ url: URL) -> Bool {
        var ok = true
        for screen in NSScreen.screens {
            do { try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:]) } catch {
                NSLog("Desk Theme: couldn't set the wallpaper: %@", error.localizedDescription)
                ok = false
            }
        }
        return ok
    }

    /// Writes "Desk Theme.txt" beside the installed screensaver so Liquid Gold Glint can follow the colour.
    static func writeSaverFile(for c: DeskThemeChoice) {
        let dir = home.appendingPathComponent("Library/Screen Savers", isDirectory: true)
        guard FileManager.default.fileExists(atPath: dir.path) else { return }
        try? DeskTheme.saverFileContents(for: c).write(to: dir.appendingPathComponent(DeskTheme.saverFileName), atomically: true, encoding: .utf8)
    }

    /// True if this folder is here now and already has a custom icon this app can see.
    /// A plugged-in drive listed in folders.json counts even without one.
    static func canChange(_ folder: URL) -> Bool {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue else { return false }
        if isVolumeRoot(folder) { return true }
        return fm.fileExists(atPath: folder.appendingPathComponent("Icon\r").path)
    }

    static func isVolumeRoot(_ folder: URL) -> Bool {
        (try? folder.resourceValues(forKeys: [.isVolumeKey]))?.isVolume == true
    }

    /// Changes one folder's icon to this look, saving its current icon to Themes/Backups the first time.
    static func applyIcon(_ t: ThemeIconTarget, look: DeskThemeChoice) -> Bool {
        let folder = DeskTheme.expand(t.path, home: home)
        let file = DeskTheme.iconURL(named: t.icon, for: look, home: home)
        guard let image = NSImage(contentsOf: file) else {
            NSLog("Desk Theme: icon missing: %@", file.path)
            return false
        }
        let backup = backUpOnce(folder, path: t.path)
        if NSWorkspace.shared.setIcon(image, forFile: folder.path, options: []) {
            NSWorkspace.shared.noteFileSystemChanged(folder.path)   // so Finder redraws it now
            return true
        }
        NSLog("Desk Theme: macOS didn't change the icon of %@", folder.path)
        // The saved picture may not be the real icon (no access yet), so try again next time.
        if let backup { try? FileManager.default.removeItem(at: backup) }
        return false
    }

    /// Saves what the folder looks like now, once, so nothing is ever lost.
    /// Returns the backup file if this call made it.
    @discardableResult
    static func backUpOnce(_ folder: URL, path: String) -> URL? {
        let dir = DeskTheme.backupsFolder(home: home)
        let file = dir.appendingPathComponent(DeskTheme.backupName(for: path))
        let fm = FileManager.default
        guard !fm.fileExists(atPath: file.path) else { return nil }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let icon = NSWorkspace.shared.icon(forFile: folder.path)
        let size = NSSize(width: 1024, height: 1024)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        icon.draw(in: NSRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        guard let png = rep.representation(using: .png, properties: [:]), (try? png.write(to: file)) != nil else { return nil }
        return file
    }
}
