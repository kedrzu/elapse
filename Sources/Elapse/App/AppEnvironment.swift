import AppKit
import Foundation

/// The composition root. Everything is constructed here and nowhere else, which
/// is what lets `Core` stay free of AppKit and testable with fakes.
@MainActor
final class AppEnvironment {

    let settings: Settings
    let store: StateStore
    let engine: ActivityEngine
    let hud: HUDController
    let menuBar = MenuBarController()
    private let assertion = ActivityAssertion()
    private var scheduler: TickScheduler!
    private var observer: SystemEventObserver!
    private var settingsWindow: SettingsWindowController?

    private let idleSource: any IdleTimeSource = HIDIdleTimeSource()
    private let wallClock: any WallClock = SystemWallClock()

    init(settings: Settings = .shared, store: StateStore = StateStore()) {
        self.settings = settings
        self.store = store

        // Before anything asks for a font. The HUD falls back to SF Mono if the
        // bundled faces are missing, so a failed registration costs a typeface
        // rather than the app — but it would cost it silently, and the pill is
        // the one surface where that would go unnoticed for a week.
        HUDFonts.registerBundled()

        let clock = SystemMonotonicClock()
        let thresholds = settings.thresholds
        let day = DayBoundary(dayStartHour: thresholds.dayStartHour, wallClock: wallClock)
        let idle = idleSource.idleSeconds()

        let restored = StateRecovery.restore(store.load(),
                                             now: wallClock.now(),
                                             idleSeconds: idle,
                                             currentBoot: BootIdentity.current,
                                             thresholds: thresholds,
                                             day: day)

        engine = ActivityEngine(clock: clock,
                                idleSource: idleSource,
                                sessionState: CGSessionStateSource(),
                                wallClock: wallClock,
                                thresholds: thresholds,
                                restoring: restored)

        engine.showsBreakTimer = settings.showBreakTimer
        engine.displayGranularity = settings.showSeconds ? 1 : 60

        hud = HUDController(settings: settings)

        scheduler = TickScheduler(
            interval: { [engine] in engine.suggestedInterval },
            onTick: { [weak self] in self?.tick() })

        observer = SystemEventObserver(engine: engine,
                                       scheduler: scheduler,
                                       onFlushNeeded: { [weak self] in self?.flush() })

        wire()
    }

    // MARK: Wiring

    private func wire() {
        engine.onChange = { [weak self] snapshot in
            guard let self else { return }
            hud.apply(snapshot, formatter: settings.timeFormatter)
            menuBar.apply(snapshot)
            // Hold off App Nap only while there is something to count. An
            // accessory app with no visible windows is a prime napping
            // candidate, and napping would delay the HUD appearing.
            //
            // A running break counter has to be included by hand: the activity
            // state during one is `.realBreak`, which is precisely when the
            // assertion is otherwise released — and a throttled timer would show
            // as a counter that visibly stutters rather than ticks.
            assertion.setHeld(snapshot.state == .active || snapshot.presentation.breakTicks)
        }

        engine.onSignificantChange = { [weak self] in
            guard let self else { return }
            store.markSignificant { [weak self] in self?.persistentState() ?? PersistentState() }
        }

        hud.onRequestSettings = { [weak self] in self?.showSettings() }
        hud.onRequestResetSession = { [weak self] in self?.engine.resetSession() }
        hud.onRequestQuit = { NSApp.terminate(nil) }

        menuBar.onRequestSettings = { [weak self] in self?.showSettings() }
        menuBar.onRequestResetSession = { [weak self] in self?.engine.resetSession() }
        menuBar.onRequestQuit = { NSApp.terminate(nil) }
        menuBar.onWillOpenMenu = { [weak self] in self?.refreshMenuBar() }
    }

    /// A reading taken for the menu rather than by the clock.
    ///
    /// Deliberately not `scheduler.kick()`: kick ticks *through* the scheduler
    /// and re-arms from inside its own event handler, which is not a call stack
    /// worth being on while a menu is starting its tracking loop. Ticking the
    /// engine and re-arming afterwards has the same effect on the counters.
    ///
    /// The explicit `apply` matters: `publish` only calls `onChange` when the
    /// snapshot actually changed, and during a break the counter is frozen, so
    /// the rows would otherwise never see the numbers they are asked for.
    private func refreshMenuBar() {
        tick()
        scheduler.reschedule()
        menuBar.apply(engine.snapshot)
    }

    func start() {
        menuBar.setShowsTime(settings.showMenuBarTime)
        menuBar.setVisible(settings.showMenuBarItem)
        menuBar.apply(engine.snapshot)
        observer.start()
        scheduler.start()

        if !settings.hasLaunchedBefore {
            // One deliberate interaction, at install time, never again.
            settings.hasLaunchedBefore = true
            showSettings()
        }
    }

    func stop() {
        scheduler.stop()
        observer.stop()
        flush()
    }

    private func tick() {
        engine.tick()
        store.markDirty { [weak self] in self?.persistentState() ?? PersistentState() }
    }

    // MARK: Persistence

    private func persistentState() -> PersistentState {
        let now = wallClock.now()
        // The engine's marker rather than a fresh idle reading: during an
        // absence the two agree, but the engine's is the one the counters were
        // actually built from, and it is what recovery trims against.
        return PersistentState(counters: engine.currentCounters,
                               lastInputWall: engine.lastInputWall,
                               snapshotWall: now,
                               bootSessionUUID: BootIdentity.current,
                               awaySinceWall: engine.awaySinceWall)
    }

    func flush() {
        store.flush(persistentState())
    }

    // MARK: Settings

    func showSettings() {
        if settingsWindow == nil {
            let controller = SettingsWindowController(settings: settings)
            controller.onSettingsChanged = { [weak self] in self?.settingsChanged() }
            controller.onResetPosition = { [weak self] in self?.hud.resetPosition() }
            settingsWindow = controller
        }
        settingsWindow?.present()
    }

    private func settingsChanged() {
        engine.showsBreakTimer = settings.showBreakTimer
        engine.displayGranularity = settings.showSeconds ? 1 : 60
        engine.thresholds = settings.thresholds
        scheduler.reschedule()
        menuBar.setShowsTime(settings.showMenuBarTime)
        menuBar.setVisible(settings.showMenuBarItem)
        menuBar.apply(engine.snapshot)
        hud.refreshMaterial()
        hud.apply(engine.snapshot, formatter: settings.timeFormatter)
    }
}
