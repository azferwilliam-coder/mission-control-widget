import XCTest
@testable import MissionCore

/// Checks for the shared Desk Theme file (the same tests in every add-on).
final class DeskThemeTests: XCTestCase {
    private func freshDefaults() -> UserDefaults {
        let name = "desktheme.tests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        addTeardownBlock { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
        return d
    }

    func testAmberDuskIsTodaysLook() {
        XCTAssertEqual(ThemeColour.amberDusk.accent.hexString, "#FFC970")
        XCTAssertEqual(ThemeColour.amberDusk.accentDim.hexString, "#F0C27A")
        XCTAssertTrue(DeskThemeChoice.standard.isOriginal)
        XCTAssertEqual(DeskThemeChoice.standard.key, "amber-dusk/lines")
    }

    func testNothingChosenReadsAsTodaysLook() {
        let d = freshDefaults()
        XCTAssertEqual(DeskTheme.read(d), .standard)
        XCTAssertFalse(DeskTheme.hasChosen(d))
        XCTAssertTrue(DeskTheme.wallpaperFollows(d))
        XCTAssertTrue(DeskTheme.iconsFollow(d))
    }

    func testChoiceRoundTripsAndPublishesHexForOtherApps() {
        let d = freshDefaults()
        let c = DeskThemeChoice(colour: .roseGold, pattern: .artDeco)
        DeskTheme.write(c, to: d)
        XCTAssertEqual(DeskTheme.read(d), c)
        XCTAssertTrue(DeskTheme.hasChosen(d))
        XCTAssertEqual(d.string(forKey: DeskTheme.Key.accentHex), "#F7B5A6")
        XCTAssertEqual(d.string(forKey: DeskTheme.Key.colour), "rose-gold")
        XCTAssertEqual(d.string(forKey: DeskTheme.Key.pattern), "deco")
    }

    func testUnknownValuesFallBackToDefault() {
        XCTAssertEqual(DeskTheme.choice(colour: "purple", pattern: "zigzag"), .standard)
        XCTAssertEqual(DeskTheme.choice(colour: "emerald", pattern: nil), DeskThemeChoice(colour: .emerald, pattern: .goldLines))
    }

    func testEveryColourAndPatternHasDistinctNamesAndColours() {
        XCTAssertEqual(ThemeColour.allCases.count, 13)
        XCTAssertEqual(ThemePattern.allCases.count, 13)
        XCTAssertEqual(ThemeColour.classic.count, 6)
        XCTAssertEqual(ThemePattern.classic.count, 6)
        XCTAssertEqual(ThemePattern.designs.count, 7)
        XCTAssertEqual(Set(ThemeColour.allCases.map(\.title)).count, 13)
        XCTAssertEqual(Set(ThemeColour.allCases.map(\.accent.hexString)).count, 13)
        XCTAssertEqual(Set(ThemePattern.allCases.map(\.title)).count, 13)
        XCTAssertEqual(Set(ThemeColour.classic.map(\.wealthWallpaper)).count, 6)
        XCTAssertEqual(Set(ThemeColour.allCases.map(\.rawValue) + ThemePattern.allCases.map(\.rawValue)).count, 26)
    }

    func testGlintColourwaysMatchTheScreensaver() {
        XCTAssertEqual(ThemeColour.classic.map(\.glintColourway),
                       ["goldNavy", "champagne", "roseGold", "platinum", "emerald", "oxblood"])
        let known: Set<String> = ["goldNavy", "champagne", "roseGold", "platinum", "emerald", "oxblood"]
        for c in ThemeColour.allCases { XCTAssertTrue(known.contains(c.glintColourway), c.title) }
    }

    func testEachDesignHasExactlyOneColourAndClassicsHaveNone() {
        for p in ThemePattern.designs {
            let c = p.designColour
            XCTAssertNotNil(c, p.title)
            XCTAssertEqual(c?.design, p)
            XCTAssertFalse(ThemeColour.classic.contains(c!))
        }
        for p in ThemePattern.classic { XCTAssertNil(p.designColour); XCTAssertFalse(p.isDesign) }
        for c in ThemeColour.classic { XCTAssertNil(c.design) }
        XCTAssertEqual(Set(ThemePattern.designs.compactMap(\.designColour)).count, 7)
        XCTAssertEqual(Set(ThemeColour.classic + ThemePattern.designs.compactMap(\.designColour)), Set(ThemeColour.allCases))
        XCTAssertEqual(Set(ThemePattern.classic + ThemePattern.designs), Set(ThemePattern.allCases))
    }

    func testPickingADesignBringsItsColourAndLeavingItGoesBack() {
        let emeraldDeco = DeskThemeChoice(colour: .emerald, pattern: .artDeco)
        let kintsugi = DeskTheme.combine(emeraldDeco, pattern: .kintsugi, lastClassic: emeraldDeco)
        XCTAssertEqual(kintsugi, DeskThemeChoice(colour: .kintsugiGold, pattern: .kintsugi))
        XCTAssertTrue(kintsugi.isValid)
        XCTAssertEqual(kintsugi.title, "Kintsugi")
        // Picking a design's colour is the same as picking the design.
        XCTAssertEqual(DeskTheme.combine(emeraldDeco, colour: .smokePearl), DeskThemeChoice(colour: .smokePearl, pattern: .smoke))
        // From a design, a classic colour brings back your last classic pattern, and a classic pattern your last colour.
        XCTAssertEqual(DeskTheme.combine(kintsugi, colour: .roseGold, lastClassic: emeraldDeco), DeskThemeChoice(colour: .roseGold, pattern: .artDeco))
        XCTAssertEqual(DeskTheme.combine(kintsugi, pattern: .honeycomb, lastClassic: emeraldDeco), DeskThemeChoice(colour: .emerald, pattern: .honeycomb))
        // With no history, today's look fills the other half.
        XCTAssertEqual(DeskTheme.combine(kintsugi, colour: .champagne), DeskThemeChoice(colour: .champagne, pattern: .goldLines))
        // Design to design, and classic to classic, as before.
        XCTAssertEqual(DeskTheme.combine(kintsugi, pattern: .orbits), DeskThemeChoice(colour: .orbitGold, pattern: .orbits))
        XCTAssertEqual(DeskTheme.combine(emeraldDeco, colour: .oxblood), DeskThemeChoice(colour: .oxblood, pattern: .artDeco))
        // A bad history entry never leaks a design into a classic look.
        XCTAssertEqual(DeskTheme.combine(kintsugi, colour: .roseGold, lastClassic: DeskThemeChoice(colour: .plumeTeal, pattern: .plume)),
                       DeskThemeChoice(colour: .roseGold, pattern: .goldLines))
        for p in ThemePattern.allCases { for c in ThemeColour.allCases {
            XCTAssertTrue(DeskTheme.combine(DeskThemeChoice(colour: c, pattern: p).normalised, colour: c).isValid)
            XCTAssertTrue(DeskTheme.combine(DeskThemeChoice(colour: c, pattern: p).normalised, pattern: p).isValid)
        } }
    }

    func testDesignsRoundTripAndRememberTheLastClassicLook() {
        let d = freshDefaults()
        XCTAssertEqual(DeskTheme.lastClassic(d), .standard)
        DeskTheme.write(DeskThemeChoice(colour: .silverFrost, pattern: .pinstripe), to: d)
        DeskTheme.write(DeskThemeChoice(colour: .flowViolet, pattern: .flowField), to: d)
        XCTAssertEqual(DeskTheme.read(d), DeskThemeChoice(colour: .flowViolet, pattern: .flowField))
        XCTAssertEqual(d.string(forKey: DeskTheme.Key.colour), "flow-violet")
        XCTAssertEqual(d.string(forKey: DeskTheme.Key.pattern), "flow")
        XCTAssertEqual(d.string(forKey: DeskTheme.Key.accentHex), "#C4A2FF")
        XCTAssertEqual(DeskTheme.lastClassic(d), DeskThemeChoice(colour: .silverFrost, pattern: .pinstripe))
        d.set("kintsugi-gold/kintsugi", forKey: DeskTheme.Key.lastClassic)
        XCTAssertEqual(DeskTheme.lastClassic(d), .standard)
    }

    func testUpgradingWhileOnAClassicLookStillRemembersIt() {
        // Emerald, Art Deco was set by the earlier version (no lastClassic yet); then a design is picked.
        let d = freshDefaults()
        d.set("emerald", forKey: DeskTheme.Key.colour)
        d.set("deco", forKey: DeskTheme.Key.pattern)
        d.set(true, forKey: DeskTheme.Key.chosen)
        DeskTheme.write(DeskThemeChoice(colour: .kintsugiGold, pattern: .kintsugi), to: d)
        XCTAssertEqual(DeskTheme.lastClassic(d), DeskThemeChoice(colour: .emerald, pattern: .artDeco))
        // Design to design keeps it.
        DeskTheme.write(DeskThemeChoice(colour: .orbitGold, pattern: .orbits), to: d)
        XCTAssertEqual(DeskTheme.lastClassic(d), DeskThemeChoice(colour: .emerald, pattern: .artDeco))
        XCTAssertEqual(DeskTheme.combine(DeskTheme.read(d), colour: .roseGold, lastClassic: DeskTheme.lastClassic(d)),
                       DeskThemeChoice(colour: .roseGold, pattern: .artDeco))
        // Nothing chosen yet: nothing remembered.
        let e = freshDefaults()
        DeskTheme.write(DeskThemeChoice(colour: .smokePearl, pattern: .smoke), to: e)
        XCTAssertEqual(DeskTheme.lastClassic(e), .standard)
    }

    func testStoredDiffersSpotsMixedUpPairs() {
        let d = freshDefaults()
        let k = DeskThemeChoice(colour: .kintsugiGold, pattern: .kintsugi)
        DeskTheme.write(k, to: d)
        XCTAssertFalse(DeskTheme.storedDiffers(from: k, in: d))
        d.set("deco", forKey: DeskTheme.Key.pattern)
        XCTAssertEqual(DeskTheme.read(d), k)
        XCTAssertTrue(DeskTheme.storedDiffers(from: k, in: d))
    }

    func testPlainFoldersUseTheColoursPlainIconsAndLeaveDesignsAlone() {
        let home = URL(fileURLWithPath: "/Users/a", isDirectory: true)
        let d = freshDefaults()
        XCTAssertFalse(DeskTheme.plainFolders(d))
        let amberPlain = DeskTheme.iconChoice(for: .standard, plain: true)
        XCTAssertEqual(amberPlain, DeskThemeChoice(colour: .amberDusk, pattern: .plain))
        XCTAssertEqual(DeskTheme.iconURL(named: "ssd", for: amberPlain, home: home).path,
                       "/Users/a/Developer/Wallpapers/Folder Icons/Themes/amber-dusk/plain/ssd.png")
        XCTAssertEqual(DeskTheme.iconChoice(for: .standard, plain: false), .standard)
        let k = DeskThemeChoice(colour: .kintsugiGold, pattern: .kintsugi)
        XCTAssertEqual(DeskTheme.iconChoice(for: k, plain: true), k)
        XCTAssertEqual(DeskTheme.iconChoice(for: DeskThemeChoice(colour: .emerald, pattern: .honeycomb), plain: true).key, "emerald/plain")
        // Plain and patterned icons are told apart, so switching re-does the folders.
        XCTAssertNotEqual(amberPlain.key, DeskThemeChoice.standard.key)
    }

    func testWantedIconsRoundTripAndRejectNonsense() {
        let d = freshDefaults()
        XCTAssertNil(DeskTheme.iconsWanted(d))
        DeskTheme.setIconsWanted(DeskThemeChoice(colour: .roseGold, pattern: .plain), in: d)
        XCTAssertEqual(DeskTheme.iconsWanted(d), DeskThemeChoice(colour: .roseGold, pattern: .plain))
        d.set("tartan/zigzag", forKey: DeskTheme.Key.iconsWanted)
        XCTAssertNil(DeskTheme.iconsWanted(d))
        XCTAssertEqual(DeskTheme.choice(fromNotificationObject: "orbit-gold/orbits"), DeskThemeChoice(colour: .orbitGold, pattern: .orbits))
        XCTAssertEqual(DeskTheme.choice(fromNotificationObject: "emerald/plume"), DeskThemeChoice(colour: .plumeTeal, pattern: .plume))
        XCTAssertNil(DeskTheme.choice(fromNotificationObject: nil))
        XCTAssertNil(DeskTheme.choice(fromNotificationObject: "hello"))
        XCTAssertEqual(DeskTheme.iconsLockURL(home: URL(fileURLWithPath: "/Users/a")).path,
                       "/Users/a/Developer/Wallpapers/Folder Icons/Themes/.icons.lock")
    }

    func testMixedUpPairsAreMended() {
        // Another add-on (or an old version) could leave a design colour with a classic pattern, or the other way round.
        XCTAssertEqual(DeskTheme.choice(colour: "terrain-cyan", pattern: "deco"), DeskThemeChoice(colour: .terrainCyan, pattern: .nightTerrain))
        XCTAssertEqual(DeskTheme.choice(colour: "emerald", pattern: "plume"), DeskThemeChoice(colour: .plumeTeal, pattern: .plume))
        XCTAssertEqual(DeskTheme.choice(colour: "kintsugi-gold", pattern: "orbits"), DeskThemeChoice(colour: .kintsugiGold, pattern: .kintsugi))
        XCTAssertEqual(DeskTheme.choice(colour: "smoke-pearl", pattern: nil), DeskThemeChoice(colour: .smokePearl, pattern: .smoke))
        XCTAssertEqual(DeskTheme.choice(colour: "ascent-green", pattern: "ascent"), DeskThemeChoice(colour: .ascentGreen, pattern: .ascent))
        XCTAssertEqual(DeskTheme.choice(colour: nil, pattern: "ascent"), DeskThemeChoice(colour: .ascentGreen, pattern: .ascent))
        XCTAssertEqual(DeskTheme.choice(colour: nil, pattern: "orbits"), DeskThemeChoice(colour: .orbitGold, pattern: .orbits))
    }

    func testDesignFiles() {
        let home = URL(fileURLWithPath: "/Users/a", isDirectory: true)
        let k = DeskThemeChoice(colour: .kintsugiGold, pattern: .kintsugi)
        XCTAssertEqual(DeskTheme.wallpaperURL(for: k, home: home).path,
                       "/Users/a/Developer/Wallpapers/Themes/kintsugi-gold-kintsugi.jpg")
        XCTAssertEqual(DeskTheme.iconURL(named: "ssd", for: k, home: home).path,
                       "/Users/a/Developer/Wallpapers/Folder Icons/Themes/kintsugi-gold/kintsugi/ssd.png")
        XCTAssertEqual(DeskTheme.saverColourway(fromFile: DeskTheme.saverFileContents(for: k)), "champagne")
    }

    func testOriginalIconsAndWallpaperForTodaysLook() {
        let home = URL(fileURLWithPath: "/Users/a", isDirectory: true)
        XCTAssertEqual(DeskTheme.iconURL(named: "cpd", for: .standard, home: home).path,
                       "/Users/a/Developer/Wallpapers/Folder Icons/Named/cpd.png")
        XCTAssertEqual(DeskTheme.wallpaperURL(for: .standard, home: home).path,
                       "/Users/a/Developer/Wallpapers/wealth-gold-lines-macbook.png")
    }

    func testMadeIconsAndWallpapersForOtherLooks() {
        let home = URL(fileURLWithPath: "/Users/a", isDirectory: true)
        let silverLines = DeskThemeChoice(colour: .silverFrost, pattern: .goldLines)
        XCTAssertEqual(DeskTheme.iconURL(named: "ssd", for: silverLines, home: home).path,
                       "/Users/a/Developer/Wallpapers/Folder Icons/Themes/silver-frost/lines/ssd.png")
        XCTAssertEqual(DeskTheme.wallpaperURL(for: silverLines, home: home).path,
                       "/Users/a/Developer/Wallpapers/wealth-platinum-lines-macbook.png")
        let amberDeco = DeskThemeChoice(colour: .amberDusk, pattern: .artDeco)
        XCTAssertEqual(DeskTheme.iconURL(named: "cpd", for: amberDeco, home: home).path,
                       "/Users/a/Developer/Wallpapers/Folder Icons/Themes/amber-dusk/deco/cpd.png")
        XCTAssertEqual(DeskTheme.wallpaperURL(for: amberDeco, home: home).path,
                       "/Users/a/Developer/Wallpapers/Themes/amber-dusk-deco.jpg")
    }

    func testFolderListSkipsBadEntries() {
        let json = """
        [{"path": "~/Desktop/CPD", "icon": "cpd"},
         {"path": "", "icon": "nxu"},
         {"path": "~/Desktop/NoIcon"},
         {"path": "~/Desktop/X", "icon": "../../etc"},
         {"path": "/Volumes/awilliam", "icon": "ssd"}]
        """
        let t = DeskTheme.targets(fromJSON: Data(json.utf8))
        XCTAssertEqual(t, [ThemeIconTarget(path: "~/Desktop/CPD", icon: "cpd"), ThemeIconTarget(path: "/Volumes/awilliam", icon: "ssd")])
        XCTAssertEqual(DeskTheme.targets(fromJSON: Data("not json".utf8)), [])
    }

    func testExpandAndBackupNames() {
        let home = URL(fileURLWithPath: "/Users/a", isDirectory: true)
        XCTAssertEqual(DeskTheme.expand("~/Desktop/CPD", home: home).path, "/Users/a/Desktop/CPD")
        XCTAssertEqual(DeskTheme.expand("/Volumes/awilliam", home: home).path, "/Volumes/awilliam")
        XCTAssertEqual(DeskTheme.backupName(for: "~/Desktop/Calming Music"), "Desktop - Calming Music.png")
        XCTAssertEqual(DeskTheme.backupName(for: "/Volumes/awilliam"), "Volumes - awilliam.png")
    }

    func testOnlyFoldersNotYetChangedArePending() {
        let a = ThemeIconTarget(path: "~/Desktop/CPD", icon: "cpd")
        let b = ThemeIconTarget(path: "/Volumes/awilliam", icon: "ssd")
        let c = DeskThemeChoice(colour: .emerald, pattern: .honeycomb)
        XCTAssertEqual(DeskTheme.pending([a, b], applied: [a.path: c.key], choice: c), [b])
        XCTAssertEqual(DeskTheme.pending([a, b], applied: [a.path: "amber-dusk/lines"], choice: c), [a, b])
    }

    func testScreensaverFileRoundTrip() {
        let text = DeskTheme.saverFileContents(for: DeskThemeChoice(colour: .silverFrost, pattern: .plain))
        XCTAssertEqual(DeskTheme.saverColourway(fromFile: text), "platinum")
        XCTAssertNil(DeskTheme.saverColourway(fromFile: "pattern=plain\n"))
        XCTAssertEqual(DeskTheme.saverColourway(fromFile: " colourway = emerald \r\n"), "emerald")
    }
}
