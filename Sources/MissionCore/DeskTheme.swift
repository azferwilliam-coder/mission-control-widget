import Foundation

// MARK: - Desk Theme (shared file)
//
// One colour and one pattern, chosen from the right-click Theme menu of any desktop add-on and followed by all of them:
// Mission Control Widget, Smart Corner, Desk Drawer, Horizon Strip, Dock Tab and Liquid Gold Glint.
// Designs (Kintsugi, Orbits...) are complete looks: each has its own colour, so it's stored as that colour plus that pattern.
// The same file lives in each app's core module. Keep every copy identical.
//
// How the apps talk to each other (also the hook for anything new, such as a future wallpaper app):
//   • The choice is stored in the shared preferences suite "com.azferwilliam.desktheme"
//     (keys below; accentHex / accentDimHex / wallpaperPath are written for apps that don't know these types).
//   • After a change, the app that changed it posts the distributed notification "com.azferwilliam.desktheme.changed".
//   • After folder icons change, it posts "com.azferwilliam.desktheme.iconsChanged".
// Nothing changes on the Mac until a theme has been chosen at least once (Key.chosen).

/// A colour as red, green and blue from 0 to 1.
public struct ThemeRGB: Equatable, Sendable {
    public let r: Double, g: Double, b: Double

    public init(hex: UInt32) {
        r = Double((hex >> 16) & 0xFF) / 255
        g = Double((hex >> 8) & 0xFF) / 255
        b = Double(hex & 0xFF) / 255
    }

    /// "#FFC970"
    public var hexString: String {
        let v = [r, g, b].map { Int(($0 * 255).rounded()) }
        return String(format: "#%02X%02X%02X", v[0], v[1], v[2])
    }
}

/// The six classic colours, then the colours that each belong to one design. Amber Dusk is today's look and the default.
public enum ThemeColour: String, CaseIterable, Sendable {
    case amberDusk = "amber-dusk"
    case champagne = "champagne"
    case roseGold = "rose-gold"
    case silverFrost = "silver-frost"
    case emerald = "emerald"
    case oxblood = "oxblood"
    // Design colours (only ever used with their own design)
    case kintsugiGold = "kintsugi-gold"
    case orbitGold = "orbit-gold"
    case flowViolet = "flow-violet"
    case terrainCyan = "terrain-cyan"
    case plumeTeal = "plume-teal"
    case smokePearl = "smoke-pearl"
    case ascentGreen = "ascent-green"

    /// The colours shown under Theme > Colour.
    public static let classic: [ThemeColour] = [.amberDusk, .champagne, .roseGold, .silverFrost, .emerald, .oxblood]

    /// The design this colour belongs to, or nil for a classic colour.
    public var design: ThemePattern? {
        switch self {
        case .kintsugiGold: return .kintsugi
        case .orbitGold: return .orbits
        case .flowViolet: return .flowField
        case .terrainCyan: return .nightTerrain
        case .plumeTeal: return .plume
        case .smokePearl: return .smoke
        case .ascentGreen: return .ascent
        default: return nil
        }
    }

    public var title: String {
        switch self {
        case .amberDusk: return "Amber Dusk"
        case .champagne: return "Champagne"
        case .roseGold: return "Rose Gold"
        case .silverFrost: return "Silver Frost"
        case .emerald: return "Emerald"
        case .oxblood: return "Oxblood"
        case .kintsugiGold: return "Kintsugi Gold"
        case .orbitGold: return "Orbit Gold"
        case .flowViolet: return "Violet"
        case .terrainCyan: return "Night Cyan"
        case .plumeTeal: return "Plume Teal"
        case .smokePearl: return "Pearl"
        case .ascentGreen: return "Spring Green"
        }
    }

    /// The highlight colour on glass (was "amber").
    public var accent: ThemeRGB {
        switch self {
        case .amberDusk: return ThemeRGB(hex: 0xFFC970)
        case .champagne: return ThemeRGB(hex: 0xF2E3C4)
        case .roseGold: return ThemeRGB(hex: 0xF7B5A6)
        case .silverFrost: return ThemeRGB(hex: 0xDCE6F2)
        case .emerald: return ThemeRGB(hex: 0x86E3B8)
        case .oxblood: return ThemeRGB(hex: 0xFFA877)
        case .kintsugiGold: return ThemeRGB(hex: 0xF2C065)
        case .orbitGold: return ThemeRGB(hex: 0xF0CC85)
        case .flowViolet: return ThemeRGB(hex: 0xC4A2FF)
        case .terrainCyan: return ThemeRGB(hex: 0x7FE9FF)
        case .plumeTeal: return ThemeRGB(hex: 0x5CE6CF)
        case .smokePearl: return ThemeRGB(hex: 0xE6E9F0)
        case .ascentGreen: return ThemeRGB(hex: 0xDCEB9C)
        }
    }

    /// A softer partner to the accent, for secondary highlights and gradients (was "amberDim").
    public var accentDim: ThemeRGB {
        switch self {
        case .amberDusk: return ThemeRGB(hex: 0xF0C27A)
        case .champagne: return ThemeRGB(hex: 0xDCCBA8)
        case .roseGold: return ThemeRGB(hex: 0xE39D8E)
        case .silverFrost: return ThemeRGB(hex: 0xBAC6D4)
        case .emerald: return ThemeRGB(hex: 0xD6B468)
        case .oxblood: return ThemeRGB(hex: 0xDEA054)
        case .kintsugiGold: return ThemeRGB(hex: 0xD8A445)
        case .orbitGold: return ThemeRGB(hex: 0xD8B068)
        case .flowViolet: return ThemeRGB(hex: 0xA27BFF)
        case .terrainCyan: return ThemeRGB(hex: 0x4FC8E6)
        case .plumeTeal: return ThemeRGB(hex: 0xE7C46A)   // the feather's gold tip
        case .smokePearl: return ThemeRGB(hex: 0xC3C8D3)
        case .ascentGreen: return ThemeRGB(hex: 0xCFE38A)
        }
    }

    /// The deeper end of gradients (Smart Corner's progress bars).
    public var accentDeep: ThemeRGB {
        switch self {
        case .amberDusk: return ThemeRGB(hex: 0xE8B55E)
        case .champagne: return ThemeRGB(hex: 0xCDB98F)
        case .roseGold: return ThemeRGB(hex: 0xD98D7E)
        case .silverFrost: return ThemeRGB(hex: 0xA3B1C2)
        case .emerald: return ThemeRGB(hex: 0x5FC496)
        case .oxblood: return ThemeRGB(hex: 0xE8895A)
        case .kintsugiGold: return ThemeRGB(hex: 0xB98A35)
        case .orbitGold: return ThemeRGB(hex: 0xC49A50)
        case .flowViolet: return ThemeRGB(hex: 0x8A62E8)
        case .terrainCyan: return ThemeRGB(hex: 0x36A8C8)
        case .plumeTeal: return ThemeRGB(hex: 0x2FB8A3)
        case .smokePearl: return ThemeRGB(hex: 0xA6ACB9)
        case .ascentGreen: return ThemeRGB(hex: 0xA9C060)
        }
    }

    /// The matching Liquid Gold Glint colourway (its Colourway raw value). Design colours use the nearest one.
    public var glintColourway: String {
        switch self {
        case .amberDusk: return "goldNavy"
        case .champagne: return "champagne"
        case .roseGold: return "roseGold"
        case .silverFrost: return "platinum"
        case .emerald: return "emerald"
        case .oxblood: return "oxblood"
        case .kintsugiGold: return "champagne"
        case .orbitGold: return "goldNavy"
        case .flowViolet: return "roseGold"
        case .terrainCyan: return "platinum"
        case .plumeTeal: return "emerald"
        case .smokePearl: return "platinum"
        case .ascentGreen: return "emerald"
        }
    }

    /// Your own wealth wallpaper in this colour (in ~/Developer/Wallpapers), used with the Gold Lines pattern.
    /// Design colours never go with Gold Lines; they fall back to the gold one.
    public var wealthWallpaper: String {
        switch self {
        case .amberDusk: return "wealth-gold-lines-macbook.png"
        case .champagne: return "wealth-champagne-minimal-macbook.png"
        case .roseGold: return "wealth-rose-gold-lines-macbook.png"
        case .silverFrost: return "wealth-platinum-lines-macbook.png"
        case .emerald: return "wealth-emerald-gold-lines-macbook.png"
        case .oxblood: return "wealth-oxblood-gold-lines-macbook.png"
        default: return "wealth-gold-lines-macbook.png"
        }
    }
}

/// The six classic patterns (on the folders and the wallpaper), then the designs (wallpapers with their own colour).
public enum ThemePattern: String, CaseIterable, Sendable {
    case goldLines = "lines"
    case artDeco = "deco"
    case constellation = "constellation"
    case honeycomb = "honeycomb"
    case pinstripe = "pinstripe"
    case plain = "plain"
    // Designs
    case kintsugi = "kintsugi"
    case orbits = "orbits"
    case flowField = "flow"
    case nightTerrain = "terrain"
    case plume = "plume"
    case smoke = "smoke"
    case ascent = "ascent"

    /// The patterns shown under Theme > Pattern.
    public static let classic: [ThemePattern] = [.goldLines, .artDeco, .constellation, .honeycomb, .pinstripe, .plain]
    /// The looks shown under Theme > Designs.
    public static let designs: [ThemePattern] = [.kintsugi, .orbits, .flowField, .nightTerrain, .plume, .smoke, .ascent]

    public var isDesign: Bool { designColour != nil }

    /// A design's own colour, or nil for a classic pattern.
    public var designColour: ThemeColour? {
        ThemeColour.allCases.first { $0.design == self }
    }

    public var title: String {
        switch self {
        case .goldLines: return "Gold Lines"
        case .artDeco: return "Art Deco"
        case .constellation: return "Constellation"
        case .honeycomb: return "Honeycomb"
        case .pinstripe: return "Pinstripe"
        case .plain: return "Plain"
        case .kintsugi: return "Kintsugi"
        case .orbits: return "Orbits"
        case .flowField: return "Flow Field"
        case .nightTerrain: return "Night Terrain"
        case .plume: return "Plume"
        case .smoke: return "Smoke"
        case .ascent: return "Ascent"
        }
    }
}

/// One colour plus one pattern.
public struct DeskThemeChoice: Equatable, Sendable {
    public var colour: ThemeColour
    public var pattern: ThemePattern

    public init(colour: ThemeColour, pattern: ThemePattern) {
        self.colour = colour
        self.pattern = pattern
    }

    /// Today's look: Amber Dusk with Gold Lines, using your original icons and wallpaper.
    public static let standard = DeskThemeChoice(colour: .amberDusk, pattern: .goldLines)

    public var isOriginal: Bool { self == .standard }

    /// "amber-dusk/lines": recorded against each folder once its icon matches this choice.
    public var key: String { "\(colour.rawValue)/\(pattern.rawValue)" }

    public var title: String { pattern.isDesign ? pattern.title : "\(colour.title), \(pattern.title)" }

    /// True for a classic colour with a classic pattern, or a design with its own colour.
    public var isValid: Bool {
        colour.design == nil ? !pattern.isDesign : colour.design == pattern
    }

    /// Mends a mixed-up pair (a design colour wins and brings its design; a design brings its colour).
    public var normalised: DeskThemeChoice {
        if isValid { return self }
        if let p = colour.design { return DeskThemeChoice(colour: colour, pattern: p) }
        if let c = pattern.designColour { return DeskThemeChoice(colour: c, pattern: pattern) }
        return self
    }
}

/// One folder (or drive) whose icon follows the theme, from folders.json.
public struct ThemeIconTarget: Codable, Equatable, Sendable {
    /// "~/Desktop/CPD" or "/Volumes/awilliam".
    public var path: String
    /// The icon's file name without ".png", such as "cpd" or "ssd".
    public var icon: String

    public init(path: String, icon: String) {
        self.path = path
        self.icon = icon
    }
}

public enum DeskTheme {
    public static let suiteName = "com.azferwilliam.desktheme"
    public static let changedNotification = "com.azferwilliam.desktheme.changed"
    public static let iconsChangedNotification = "com.azferwilliam.desktheme.iconsChanged"

    public enum Key {
        public static let colour = "colour"
        public static let pattern = "pattern"
        /// True once a theme has been picked. Until then nothing on the Mac is changed.
        public static let chosen = "chosen"
        public static let wallpaperFollows = "wallpaperFollows"     // default true
        public static let iconsFollow = "iconsFollow"               // default true
        public static let accentHex = "accentHex"
        public static let accentDimHex = "accentDimHex"
        public static let wallpaperPath = "wallpaperPath"
        /// The wallpaper you had before the first theme change.
        public static let originalWallpaperPath = "originalWallpaperPath"
        /// [folder path from folders.json: choice key] for icons already changed.
        public static let appliedIcons = "appliedIcons"
        /// The last classic colour and pattern ("emerald/deco"), so leaving a design goes back to it.
        public static let lastClassic = "lastClassic"
        /// Plain folders (and SSD) in the theme's colour, whatever the pattern. Default off.
        public static let plainFolders = "plainFolders"
        /// The icon look the folders should show now ("amber-dusk/plain"). Any add-on catches folders up to it.
        public static let iconsWanted = "iconsWanted"
    }

    // MARK: Reading and writing the choice

    public static func choice(colour: String?, pattern: String?) -> DeskThemeChoice {
        DeskThemeChoice(colour: colour.flatMap(ThemeColour.init(rawValue:)) ?? .amberDusk,
                        pattern: pattern.flatMap(ThemePattern.init(rawValue:)) ?? .goldLines).normalised
    }

    /// The look after picking a colour and/or a pattern (or a design, which is passed as its pattern).
    /// Picking a classic colour while a design is showing brings back your last classic pattern, and the other way round.
    public static func combine(_ current: DeskThemeChoice, colour: ThemeColour? = nil, pattern: ThemePattern? = nil,
                               lastClassic: DeskThemeChoice = .standard) -> DeskThemeChoice {
        if let p = pattern, let c = p.designColour { return DeskThemeChoice(colour: c, pattern: p) }
        if let c = colour, let p = c.design { return DeskThemeChoice(colour: c, pattern: p) }
        let back = lastClassic.isValid && !lastClassic.pattern.isDesign ? lastClassic : .standard
        var c = colour ?? current.colour
        var p = pattern ?? current.pattern
        if c.design != nil { c = back.colour }
        if p.isDesign { p = back.pattern }
        return DeskThemeChoice(colour: c, pattern: p)
    }

    public static func lastClassic(_ d: UserDefaults) -> DeskThemeChoice {
        guard let key = d.string(forKey: Key.lastClassic) else { return .standard }
        let parts = key.split(separator: "/").map(String.init)
        let c = choice(colour: parts.first, pattern: parts.count > 1 ? parts[1] : nil)
        return c.pattern.isDesign ? .standard : c
    }

    /// Older add-ons that don't know the designs simply read a design as Amber Dusk, Gold Lines.
    public static func read(_ d: UserDefaults) -> DeskThemeChoice {
        choice(colour: d.string(forKey: Key.colour), pattern: d.string(forKey: Key.pattern))
    }

    public static func write(_ c: DeskThemeChoice, to d: UserDefaults) {
        // Remember the last classic look, so leaving a design goes back to it (even one an older version set).
        if !c.pattern.isDesign {
            d.set(c.key, forKey: Key.lastClassic)
        } else if hasChosen(d), d.string(forKey: Key.colour) != c.colour.rawValue {
            let previous = read(d)
            if !previous.pattern.isDesign { d.set(previous.key, forKey: Key.lastClassic) }
        }
        d.set(c.colour.rawValue, forKey: Key.colour)
        d.set(c.pattern.rawValue, forKey: Key.pattern)
        d.set(c.colour.accent.hexString, forKey: Key.accentHex)
        d.set(c.colour.accentDim.hexString, forKey: Key.accentDimHex)
        d.set(true, forKey: Key.chosen)
    }

    /// True when the stored words aren't exactly this choice (such as a mixed-up pair another version left).
    public static func storedDiffers(from c: DeskThemeChoice, in d: UserDefaults) -> Bool {
        d.string(forKey: Key.colour) != c.colour.rawValue || d.string(forKey: Key.pattern) != c.pattern.rawValue
    }

    public static func hasChosen(_ d: UserDefaults) -> Bool { d.bool(forKey: Key.chosen) }

    public static func plainFolders(_ d: UserDefaults) -> Bool { d.bool(forKey: Key.plainFolders) }

    /// The icons that go with a look: with Plain Folders on, a classic look uses its colour's plain folders.
    /// Designs already have plain folders, so they're unchanged.
    public static func iconChoice(for c: DeskThemeChoice, plain: Bool) -> DeskThemeChoice {
        guard plain, !c.pattern.isDesign else { return c }
        return DeskThemeChoice(colour: c.colour, pattern: .plain)
    }

    /// The icon look the folders should show, or nil if none has been asked for yet.
    public static func iconsWanted(_ d: UserDefaults) -> DeskThemeChoice? {
        guard let key = d.string(forKey: Key.iconsWanted) else { return nil }
        let parts = key.split(separator: "/").map(String.init)
        guard parts.count == 2, ThemeColour(rawValue: parts[0]) != nil, ThemePattern(rawValue: parts[1]) != nil else { return nil }
        return choice(colour: parts[0], pattern: parts[1])
    }

    public static func setIconsWanted(_ c: DeskThemeChoice, in d: UserDefaults) {
        d.set(c.key, forKey: Key.iconsWanted)
    }

    /// The text sent with the change notification ("emerald/deco"), so other add-ons needn't wait for preferences.
    public static func choice(fromNotificationObject text: String?) -> DeskThemeChoice? {
        guard let text else { return nil }
        let parts = text.split(separator: "/").map(String.init)
        guard parts.count == 2, ThemeColour(rawValue: parts[0]) != nil, ThemePattern(rawValue: parts[1]) != nil else { return nil }
        return choice(colour: parts[0], pattern: parts[1])
    }

    public static func wallpaperFollows(_ d: UserDefaults) -> Bool {
        d.object(forKey: Key.wallpaperFollows) as? Bool ?? true
    }

    public static func iconsFollow(_ d: UserDefaults) -> Bool {
        d.object(forKey: Key.iconsFollow) as? Bool ?? true
    }

    // MARK: Files (all in ~/Developer/Wallpapers)

    public static func wallpapersFolder(home: URL) -> URL {
        home.appendingPathComponent("Developer/Wallpapers", isDirectory: true)
    }

    public static func iconsFolder(home: URL) -> URL {
        wallpapersFolder(home: home).appendingPathComponent("Folder Icons", isDirectory: true)
    }

    /// Where the made-for-the-theme icons, wallpapers, folder list and backups live.
    public static func themesFolder(home: URL) -> URL {
        iconsFolder(home: home).appendingPathComponent("Themes", isDirectory: true)
    }

    /// Gold Lines uses your own wealth wallpapers; other patterns and the designs use the matching made ones
    /// ("Themes/kintsugi-gold-kintsugi.jpg").
    public static func wallpaperURL(for c: DeskThemeChoice, home: URL) -> URL {
        if c.pattern == .goldLines {
            return wallpapersFolder(home: home).appendingPathComponent(c.colour.wealthWallpaper)
        }
        return wallpapersFolder(home: home).appendingPathComponent("Themes/\(c.colour.rawValue)-\(c.pattern.rawValue).jpg")
    }

    /// Amber Dusk with Gold Lines is your untouched original; every other look has its own copy.
    public static func iconURL(named icon: String, for c: DeskThemeChoice, home: URL) -> URL {
        if c.isOriginal {
            return iconsFolder(home: home).appendingPathComponent("Named/\(icon).png")
        }
        return themesFolder(home: home).appendingPathComponent("\(c.colour.rawValue)/\(c.pattern.rawValue)/\(icon).png")
    }

    public static func folderListURL(home: URL) -> URL {
        themesFolder(home: home).appendingPathComponent("folders.json")
    }

    public static func backupsFolder(home: URL) -> URL {
        themesFolder(home: home).appendingPathComponent("Backups", isDirectory: true)
    }

    /// A file name for a folder's backup icon: "~/Desktop/CPD" → "Desktop - CPD.png".
    public static func backupName(for path: String) -> String {
        var p = path
        if p.hasPrefix("~/") { p.removeFirst(2) }
        let parts = p.split(separator: "/").map(String.init).filter { !$0.isEmpty }
        let name = parts.joined(separator: " - ")
        return (name.isEmpty ? "root" : name) + ".png"
    }

    /// The folder list. Bad or missing entries are skipped; a broken file gives an empty list (nothing changes).
    public static func targets(fromJSON data: Data) -> [ThemeIconTarget] {
        struct Loose: Decodable { var path: String?; var icon: String? }
        guard let loose = try? JSONDecoder().decode([Loose].self, from: data) else { return [] }
        let list = loose.compactMap { e -> ThemeIconTarget? in
            guard let p = e.path, let i = e.icon else { return nil }
            return ThemeIconTarget(path: p, icon: i)
        }
        return list.filter { !$0.path.isEmpty && !$0.icon.isEmpty && !$0.icon.contains("/") && !$0.icon.contains("..") }
    }

    /// "~/Desktop/CPD" → /Users/you/Desktop/CPD. Absolute paths are kept.
    public static func expand(_ path: String, home: URL) -> URL {
        if path == "~" { return home }
        if path.hasPrefix("~/") { return home.appendingPathComponent(String(path.dropFirst(2))) }
        return URL(fileURLWithPath: path)
    }

    /// The file that stops two add-ons changing icons at the same moment.
    public static func iconsLockURL(home: URL) -> URL {
        themesFolder(home: home).appendingPathComponent(".icons.lock")
    }

    /// The folders that don't yet show this choice.
    public static func pending(_ targets: [ThemeIconTarget], applied: [String: String], choice: DeskThemeChoice) -> [ThemeIconTarget] {
        targets.filter { applied[$0.path] != choice.key }
    }

    /// The line Liquid Gold Glint reads to follow the theme.
    public static func saverFileContents(for c: DeskThemeChoice) -> String {
        "colourway=\(c.colour.glintColourway)\npattern=\(c.pattern.rawValue)\n"
    }

    /// Reads the colourway back out of that file ("goldNavy"), or nil.
    public static func saverColourway(fromFile text: String) -> String? {
        for line in text.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, parts[0] == "colourway", !parts[1].isEmpty { return parts[1] }
        }
        return nil
    }

    /// The file the screensaver reads, next to the installed saver.
    public static let saverFileName = "Desk Theme.txt"
}
