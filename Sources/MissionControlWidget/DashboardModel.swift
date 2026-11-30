import Foundation
import AppKit
import MissionCore

/// Everything the drawer shows, refreshed on timers.
@MainActor
final class DashboardModel: ObservableObject {
    @Published var now = Date()
    @Published var cpu: Double?
    @Published var memory: Double?
    @Published var battery: BatteryReading?
    /// The rings at the bottom of the drawer: this Mac and connected Bluetooth devices.
    @Published var devices: [DeviceBattery] = []
    @Published var disk: DiskReading?
    @Published var network: NetRate?
    @Published var temperature: Double?
    @Published var fan: Double?
    @Published var thermal: ThermalLevel = .nominal
    @Published var weather: WeatherNow?
    @Published var nextEvent: CalendarItem?
    @Published var calendarOff = false
    /// Which month the drawer's calendar shows: 0 = this month, -1 = last month, and so on.
    @Published var monthOffset = 0
    /// Midnights of days in the shown month (and its edges) that have events.
    @Published var eventDays: Set<Date> = []
    /// False while the screens are asleep, so animations can stop.
    @Published var screensAwake = true
    /// False while the widget is completely covered by other windows, so animations can stop too.
    @Published var widgetVisible = true
    var shouldAnimate: Bool { screensAwake && widgetVisible }
    @Published var focus = FocusTimer()
    /// When a bead of light last ran along the tab (a meeting ten minutes away, the focus timer finishing).
    @Published var beadAt: Date?
    /// The meetings it has run for, so it runs once per meeting.
    private var beadEvents: Set<String> = []
    /// Meetings starting in the next hour, for the ten-minute bead (kept apart from the shown event,
    /// which can be one already under way).
    private var upcoming: [CalendarItem] = []
    @Published private(set) var status: Status = .calm

    let homeZone = TimeZone(identifier: "Asia/Brunei") ?? .current
    let londonZone = TimeZone(identifier: "Europe/London") ?? TimeZone(secondsFromGMT: 0)!
    /// Event times follow the Mac's own clock, like the Calendar app.
    var eventZone = TimeZone.current { didSet { gridCalendar = Self.makeGridCalendar(eventZone) } }

    /// The calendar used for the month grid: the Mac's own time zone and first day of the week.
    private(set) var gridCalendar = DashboardModel.makeGridCalendar(.current)

    nonisolated private static func makeGridCalendar(_ zone: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        c.locale = Locale(identifier: "en_GB")
        c.firstWeekday = Calendar.autoupdatingCurrent.firstWeekday
        return c
    }
    var shownMonth: Date { MonthGrid.monthStart(of: now, offset: monthOffset, calendar: gridCalendar) }
    private var eventDaysKey: Date?

    private var previousTicks: [CPUTicks] = []
    private var previousNet: NetSample?
    private var weatherRetryAt: Date?
    private var cpuSmooth = Smoother(weight: 0.2)
    private var smc: SMC?
    private var timers: [Timer] = []
    private let calendar = CalendarService()
    private let weatherService = WeatherService()
    private var tickCount = 0
    private var registryDevices: [DeviceBattery] = []
    private var profilerDevices: [DeviceBattery] = []
    private var profilerAt: Date?
    private var profilerFailures = 0
    /// Set by the window while the drawer is open, so AirPods are checked more often then.
    var drawerOpen = false {
        didSet {
            guard drawerOpen && !oldValue else { return }
            // Bring the drawer's figures up to date straight away (they're only published while it's open).
            now = Date()
            publishDrawerReadings()
            refreshAccessories(force: false)
        }
    }

    // The latest readings. While the drawer is closed nothing on screen shows them, so they are kept here
    // instead of being published every second (which redrew the whole widget, glass and all, each tick).
    private var latestCPU: Double?
    private var latestMemory: Double?
    private var latestNetwork: NetRate?
    private var latestTemperature: Double?
    private var latestFan: Double?

    private func publishDrawerReadings() {
        if cpu != latestCPU { cpu = latestCPU }
        if memory != latestMemory { memory = latestMemory }
        if network != latestNetwork { network = latestNetwork }
        if temperature != latestTemperature { temperature = latestTemperature }
        if fan != latestFan { fan = latestFan }
    }

    /// Sample data used for screenshots, so they never show anything personal.
    static func demo() -> DashboardModel {
        let m = DashboardModel()
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = m.homeZone
        m.now = cal.date(from: DateComponents(year: 2026, month: 11, day: 21, hour: 21, minute: 47)) ?? Date()
        m.cpu = 0.23
        m.memory = 0.61
        m.battery = BatteryReading(level: 0.84, charging: true, onPower: true)
        m.disk = DiskReading(free: 312_000_000_000, total: 994_000_000_000)
        m.network = NetRate(down: 84_200_000, up: 12_600_000)
        m.temperature = 48
        m.fan = 1850
        m.weather = WeatherNow(celsius: 29, code: 80, fetchedAt: m.now)
        let runStart = cal.date(from: DateComponents(year: 2026, month: 11, day: 22, hour: 18, minute: 30)) ?? m.now
        m.nextEvent = CalendarItem(title: "Evening Run", start: runStart,
                                   end: runStart.addingTimeInterval(3600), isAllDay: false)
        m.eventZone = m.homeZone
        m.eventDays = [3, 9, 14, 22, 25, 26, 28].compactMap {
            cal.date(from: DateComponents(year: 2026, month: 11, day: $0))
        }.reduce(into: Set<Date>()) { $0.insert($1) }
        m.registryDevices = [DeviceBattery(name: "Magic Mouse", kind: .mouse, level: 0.62),
                             DeviceBattery(name: "Magic Keyboard", kind: .keyboard, level: 0.91)]
        m.profilerDevices = [DeviceBattery(name: "AirPods Pro", kind: .headphones, level: 0.70,
                                           parts: [BatteryPart(label: "Left", level: 0.72), BatteryPart(label: "Right", level: 0.70),
                                                   BatteryPart(label: "Case", level: 0.45)])]
        m.rebuildDevices()
        m.focus = FocusTimer()
        m.focus.toggle(at: m.now.addingTimeInterval(-(25 * 60 - (18 * 60 + 42))))
        m.recomputeStatus()
        return m
    }

    func start() {
        smc = SMC()
        sampleFast()
        sampleSlow()
        refreshAccessories(force: true)
        calendar.onChange = { [weak self] in self?.refreshEvent() }
        calendar.start()
        // Horizon Strip asks for the focus timer when it opens.
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name(FocusBroadcast.request), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.broadcastFocus() }
        }
        refreshWeather()

        let fast = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        fast.tolerance = 0.2
        RunLoop.main.add(fast, forMode: .common)
        timers.append(fast)

        // Catch up straight after the Mac wakes.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.previousNet = nil
                self?.previousTicks = []
                self?.sampleSlow()
                self?.refreshAccessories(force: true)
                self?.refreshWeather()
                self?.refreshEvent()
            }
        }
        // Follow the Mac's time zone when it changes (travelling), for event times and the calendar.
        NotificationCenter.default.addObserver(forName: .NSSystemTimeZoneDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.eventZone = .current
                self?.now = Date()
                self?.refreshEvent()
            }
        }
        // Stop animating while the displays sleep.
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.screensAwake = false }
        }
        ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.screensAwake = true }
        }
    }

    /// Called every second by the window, so it can double-check the pointer.
    var onTick: (() -> Void)?

    private func tick() {
        tickCount += 1
        let now = Date()
        // The tab shows hours and minutes only, so while the drawer is closed the clock is published once a
        // minute; the open drawer (seconds on the focus timer) gets it every second.
        if drawerOpen || Int(now.timeIntervalSince1970 / 60) != Int(self.now.timeIntervalSince1970 / 60) {
            self.now = now
        }
        sampleFast()
        // Ticked on a copy, so the published timer only changes (and redraws) when it actually finishes.
        var f = focus
        let finished = f.tick(at: now)
        if finished { focus = f }
        // Only chime if it finished just now, not if it ran out while the Mac was asleep.
        if finished, focus.justFinished(at: now) {
            beadAt = now
            NSSound(named: "Glass")?.play()
            broadcastFocus()
        } else if focus.isRunning, tickCount % 60 == 0 {
            // Once a minute while running, in case Horizon Strip missed the start.
            broadcastFocus()
        }
        if tickCount % 10 == 0 { sampleSlow() }
        if tickCount % 30 == 0, screensAwake { refreshAccessories(force: false) }
        if tickCount % 300 == 0 { refreshEvent() } else if eventDaysKey != shownMonth { refreshEventDays() }
        // Move on as soon as the shown event ends, rather than at the next five-minute check.
        if let e = nextEvent, now >= e.end { refreshEvent() }
        if tickCount % 60 == 1 { upcoming = calendar.upcoming(after: now) }
        if let k = EdgeBead.meetingSoon(upcoming, now: now, shown: beadEvents) {
            if beadEvents.count > 200 { beadEvents.removeAll() }
            beadEvents.insert(k)
            beadAt = now
        }
        if tickCount % (20 * 60) == 0 { refreshWeather() }
        if let r = weatherRetryAt, now >= r { weatherRetryAt = nil; refreshWeather() }
        if let w = weather, !Weather.isFresh(w, now: now) { weather = nil }
        recomputeStatus()
        onTick?()
    }

    private func sampleFast() {
        let ticks = CPUSampler.read()
        if let u = CPUMath.usage(previous: previousTicks, current: ticks) {
            latestCPU = cpuSmooth.add(u)
        }
        previousTicks = ticks
        latestMemory = MemorySampler.read() ?? latestMemory

        let t = ProcessInfo.processInfo.systemUptime
        if let c = NetworkSampler.read(now: t) {
            if let p = previousNet, let r = NetworkMath.rate(previous: p, current: c) { latestNetwork = r }
            previousNet = c
        }
        if drawerOpen { publishDrawerReadings() }
    }

    private func sampleSlow() {
        // Published only when something actually changed, so an unchanged reading never redraws the widget.
        let b = BatterySampler.read()
        if b != battery { battery = b }
        let d = DiskSampler.read() ?? disk
        if d != disk { disk = d }
        let th = ThermalSampler.read()
        if th != thermal { thermal = th }
        latestTemperature = smc?.cpuTemperature()
        latestFan = smc?.fanSpeed()
        if drawerOpen { publishDrawerReadings() }
        rebuildDevices()
    }

    /// Magic accessories every call (cheap); AirPods through System Information only every
    /// 2 minutes, or every 30 seconds while the drawer is open.
    func refreshAccessories(force: Bool) {
        registryDevices = AccessorySampler.readRegistry()
        rebuildDevices()
        let gap: TimeInterval = drawerOpen ? 25 : 115  // a little under 30 s / 2 min, so the 30-second tick never just misses it
        if !force, let last = profilerAt, Date().timeIntervalSince(last) < gap { return }
        profilerAt = Date()
        AccessorySampler.readProfiler { [weak self] found in
            guard let self else { return }
            if let found {
                self.profilerFailures = 0
                self.profilerDevices = found
            } else {
                // A failed check keeps the last rings, but not for ever: after three in a row they go.
                self.profilerFailures += 1
                guard self.profilerFailures >= 3 else { return }
                self.profilerDevices = []
            }
            self.rebuildDevices()
        }
    }

    func clearAccessoriesForSnapshot() {
        registryDevices = []
        profilerDevices = []
    }

    func setMouseLevelForSnapshot(_ level: Double) {
        registryDevices = registryDevices.map { $0.kind == .mouse ? DeviceBattery(name: $0.name, kind: .mouse, level: level) : $0 }
        rebuildDevices()
    }

    func rebuildDevices() {
        let mac = battery.map { DeviceBattery(name: "This Mac", kind: .mac, level: $0.level, charging: $0.charging) }
        let list = BatteryRules.combine(mac: mac, registry: registryDevices, profiler: profilerDevices)
        if list != devices { devices = list }
        recomputeStatus()
    }

    func refreshWeather() {
        weatherService.refresh { [weak self] w in
            guard let self else { return }
            if let w {
                if w != self.weather { self.weather = w }
            } else {
                // Try again in a minute rather than waiting 20.
                self.weatherRetryAt = Date().addingTimeInterval(60)
            }
        }
    }

    func refreshEvent() {
        let next = calendar.next(after: Date())
        if next != nextEvent { nextEvent = next }
        if calendar.accessDenied != calendarOff { calendarOff = calendar.accessDenied }
        refreshEventDays()
    }

    /// Reloads the dots for the month on show, covering the greyed days either side too.
    func refreshEventDays() {
        let c = gridCalendar
        let weeks = MonthGrid.weeks(for: shownMonth, today: now, calendar: c)
        guard let first = weeks.first?.first?.date, let lastDay = weeks.last?.last?.date,
              let end = c.date(byAdding: .day, value: 1, to: lastDay) else { return }
        let days = MonthGrid.eventDays(calendar.events(from: first, to: end), from: first, to: end, calendar: c)
        if days != eventDays { eventDays = days }
        eventDaysKey = shownMonth
    }

    func showMonth(offset: Int) {
        monthOffset = max(-120, min(120, offset))
        now = Date()
        refreshEventDays()
    }

    func toggleFocus() {
        now = Date()
        focus.toggle(at: now)
        recomputeStatus()
        broadcastFocus()
    }

    func resetFocus() {
        focus.reset()
        recomputeStatus()
        broadcastFocus()
    }

    /// Tells other apps (Horizon Strip) about the focus timer, so they can show it too.
    func broadcastFocus() {
        DistributedNotificationCenter.default().postNotificationName(Notification.Name(FocusBroadcast.name), object: nil,
                                                                     userInfo: FocusBroadcast.payload(focus, now: Date()),
                                                                     deliverImmediately: true)
    }

    func recomputeStatus() {
        let s = StatusRules.evaluate(StatusInputs(
            cpu: latestCPU ?? cpu, memory: latestMemory ?? memory,
            batteryLevel: battery?.level, batteryCharging: battery?.charging ?? false,
            diskFreeFraction: disk.map { DiskMath.freeFraction(free: $0.free, total: $0.total) },
            thermal: thermal,
            focusJustFinished: focus.justFinished(at: Date()),
            lowDevice: BatteryRules.lowestAccessory(devices)?.name))
        if s != status { status = s }
    }

    // MARK: Words for the drawer

    var temperatureLine: String {
        var parts: [String] = []
        if let t = temperature { parts.append(Format.degrees(t)) } else { parts.append(thermal.word) }
        if let f = fan, f > 0 { parts.append(Format.rpm(f)) }
        return parts.joined(separator: " · ")
    }
}
