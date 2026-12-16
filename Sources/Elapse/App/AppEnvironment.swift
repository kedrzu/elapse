import AppKit
import Foundation

/// The composition root. Everything is constructed here and nowhere else, which
/// is what lets `Core` stay free of AppKit and testable with fakes.
@MainActor
final class AppEnvironment {

    let settings: Settings
    let store: StateStore
    let eventLog: EventLog
    let engine: ActivityEngine
    let hud: HUDController
    let menuBar = MenuBarController()
    let updater: AppUpdater
    /// What Settings shows of the updater. Built here, outlives the window,
    /// so a status that changed while it was closed is already there on opening.
    let updates: UpdatesModel
    private let assertion = ActivityAssertion()
    private var scheduler: TickScheduler!
    private var observer: SystemEventObserver!
    private var window: AppWindowController?

    private let idleSource: any IdleTimeSource = HIDIdleTimeSource()
    private let wallClock: any WallClock = SystemWallClock()

    init(settings: Settings = .shared,
         store: StateStore = StateStore(),
         eventLog: EventLog = EventLog()) {
        self.settings = settings
        self.store = store
        self.eventLog = eventLog

        // Before anything asks for a font. The HUD falls back to SF Mono if the
        // bundled faces are missing, so a failed registration costs a typeface
        // rather than the app — but it would cost it silently, and the pill is
        // the one surface where that would go unnoticed for a week.
        HUDFonts.registerBundled()

        let clock = SystemMonotonicClock()
        let thresholds = settings.thresholds
        let day = DayBoundary(dayStartHour: thresholds.dayStartHour, wallClock: wallClock)
        let idle = idleSource.idleSeconds()

        // Before anything is appended, which is the only moment the log is not
        // being written to — and before the stop marker is read, which on the
        // first launch after the split still lives in the old single file.
        // A marker from long ago cannot vouch for anything either way:
        // `StateRecovery` only trusts one written with the snapshot it found.
        eventLog.migrateLegacyLog()

        let restored = StateRecovery.restore(store.load(),
                                             now: wallClock.now(),
                                             idleSeconds: idle,
                                             currentBoot: BootIdentity.current,
                                             lastStop: eventLog.last([.appStopped]),
                                             thresholds: thresholds,
                                             day: day)

        // A session recovery judged to be over gets its ending written now: the
        // run that owned it is gone, so nothing else ever will.
        if let closed = restored?.closedSession { eventLog.append(closed) }
        eventLog.append(SessionEvent(at: wallClock.now(), kind: .appStarted))

        engine = ActivityEngine(clock: clock,
                                idleSource: idleSource,
                                sessionState: CGSessionStateSource(),
                                runningApps: WorkspaceRunningAppsSource(),
                                wallClock: wallClock,
                                thresholds: thresholds,
                                restoring: restored?.counters,
                                sessionStartedWall: restored?.sessionStartedWall)

        engine.displayGranularity = settings.showSeconds ? 1 : 60
        engine.excludedBundleIDs = settings.excludedBundleIDs

        hud = HUDController(settings: settings)

        // The environment is never built under tests (`AppDelegate`), but the
        // policy is asked anyway: it is the one place that says when an
        // updater may run, and a test host is one of the answers.
        updater = AppUpdater(start: UpdaterStartPolicy.shouldStart(
                                 isRunningTests: AppDelegate.isRunningTests,
                                 isDebugBuild: UpdaterStartPolicy.isDebugBuild,
                                 isAccelerated: StorageLocation.isAccelerated),
                             currentState: { [engine] in engine.snapshot.state })
        updates = UpdatesModel(status: updater.status,
                               version: UpdatesModel.bundleVersion,
                               isEnabled: updater.isEnabled,
                               checkForUpdates: { [updater] in updater.checkForUpdates() },
                               installNow: { [updater] in updater.installNow() })

        scheduler = TickScheduler(
            // A peeked pill is a pill on screen, and the engine does not know
            // that: its cadence is chosen for a *hidden* HUD and jumps in
            // fifteens. Cap it here, in the one place that knows about both —
            // `Core` has no business learning what a peek is. A peek is measured
            // in seconds, so a second of ticking costs nothing worth naming.
            //
            // The window's sidebar is the same kind of surface: a live counter
            // on screen, which a fifteen-second cadence would visibly stall.
            interval: { [weak self, engine, hud] in
                let onScreen = hud.isPeeking || self?.window?.isVisible == true
                return onScreen ? min(engine.suggestedInterval, 1) : engine.suggestedInterval
            },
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
            window?.apply(snapshot, formatter: settings.timeFormatter, live: liveSession(snapshot))
            // Hold off App Nap only while there is something to count. An
            // accessory app with no visible windows is a prime napping
            // candidate, and napping would delay the HUD appearing.
            //
            // A running break counter has to be included by hand: the activity
            // state during one is `.realBreak`, which is precisely when the
            // assertion is otherwise released — and a throttled timer would show
            // as a counter that visibly stutters rather than ticks.
            assertion.setHeld(snapshot.state == .active || snapshot.presentation.breakTicks)
            // A waiting update installs in a real break, when there is no
            // session left for the relaunch to interrupt.
            updater.activityChanged(snapshot.state)
        }

        engine.onEvent = { [weak self] event in
            self?.eventLog.append(event)
            self?.window?.history.record(event)
        }

        engine.onSignificantChange = { [weak self] in
            guard let self else { return }
            store.markSignificant { [weak self] in self?.persistentState() ?? PersistentState() }
        }

        hud.onRequestOpenWindow = { [weak self] in self?.showWindow() }
        hud.onRequestHistory = { [weak self] in self?.showWindow(.history) }
        hud.onRequestSettings = { [weak self] in self?.showWindow(.settings) }
        hud.onRequestResetSession = { [weak self] in self?.engine.resetSession() }
        hud.onRequestQuit = { NSApp.terminate(nil) }
        // Only re-arms the timer; deliberately no tick. Ticking synchronously
        // from inside a menu's tracking loop is what `refreshMenuBar` exists to
        // avoid, and it buys nothing here: the pill has already been redrawn
        // from the last snapshot, the next tick lands within a second, and the
        // fade-in takes 1.2 s — so the first legible frame is a fresh one either
        // way.
        hud.onPeekChanged = { [weak self] in self?.scheduler.reschedule() }

        menuBar.onRequestOpenWindow = { [weak self] in self?.toggleWindow() }
        menuBar.onRequestHistory = { [weak self] in self?.showWindow(.history) }
        menuBar.onRequestSettings = { [weak self] in self?.showWindow(.settings) }
        menuBar.onRequestResetSession = { [weak self] in self?.engine.resetSession() }
        menuBar.onRequestQuit = { NSApp.terminate(nil) }
        menuBar.onWillOpenMenu = { [weak self] in self?.refreshMenuBar() }
        // The menu learns a title and an action, never the status: the same
        // item checks, or restarts into an update that is already waiting.
        menuBar.updateItemTitle = { [updater] in
            guard updater.isEnabled else { return nil }
            if case .ready(let version) = updater.status { return MenuBarStrings.restartToUpdate(version) }
            return MenuBarStrings.checkForUpdates
        }
        menuBar.onRequestUpdate = { [updater] in
            if case .ready = updater.status {
                updater.installNow()
            } else {
                updater.checkForUpdates()
            }
        }
        updater.onStatusChange = { [updates] status in updates.status = status }
        menuBar.onMenuOpenChanged = { [weak self] open in
            self?.hud.setPeek(.menu, held: open)
        }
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
    /// the button would otherwise never see the number it is asked for.
    private func refreshMenuBar() {
        tick()
        scheduler.reschedule()
        menuBar.apply(engine.snapshot)
    }

    func start() {
        menuBar.setShowsTime(settings.showMenuBarTime)
        menuBar.setVisible(settings.showMenuBarItem)
        menuBar.apply(engine.snapshot)
        // Seeds the HUD's copy of the snapshot so a peek taken before the first
        // tick has real numbers to draw rather than a blank `EngineSnapshot`.
        hud.apply(engine.snapshot, formatter: settings.timeFormatter)
        observer.start()
        scheduler.start()

        // After `scheduler.start()`: the flash re-decides the tick interval
        // through `onPeekChanged`, and `reschedule()` on a scheduler that has not
        // started yet is a no-op — the pill would spend its glance frozen on the
        // seed snapshot.
        flashHUD()

        if !settings.hasLaunchedBefore {
            // One deliberate interaction, at install time, never again — and the
            // one moment the pill is worth showing on sight, since it is the
            // thing being configured and would not otherwise appear for
            // forty-five minutes.
            settings.hasLaunchedBefore = true
            showWindow(.settings)
        }
    }

    func stop() {
        scheduler.stop()
        observer.stop()
        // The marker goes down before the snapshot, so the next launch can check
        // that the two belong together and read the gap since as a rebuild
        // rather than as time nobody watched.
        eventLog.append(SessionEvent(at: wallClock.now(), kind: .appStopped, reason: "clean"))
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
                               awaySinceWall: engine.awaySinceWall,
                               sessionStartedWall: engine.sessionStartedWall)
    }

    func flush() {
        store.flush(persistentState())
    }

    /// A glance at the counters on a cold start. The pill is the only sign that
    /// anything happened, since there is no Dock icon to bounce — and a window
    /// thrown up at every login would be the opposite of passive. A launch of
    /// an app that is already running opens the window instead (§22).
    func flashHUD() {
        hud.flash()
    }

    // MARK: Window

    /// Opens the window on `tab`, or on the page it showed last.
    func showWindow(_ tab: WindowTab? = nil) {
        if window == nil {
            let controller = AppWindowController(settings: settings, history: makeHistory(),
                                                 updates: updates)
            controller.onSettingsChanged = { [weak self] in self?.settingsChanged() }
            controller.onResetPosition = { [weak self] in self?.hud.resetPosition() }
            controller.onSettingsVisibilityChanged = { [weak self] visible in
                self?.hud.setPeek(.settings, held: visible)
            }
            // Only re-arms the timer, as `onPeekChanged` does: the cadence is
            // decided in the interval closure, which reads the window itself.
            controller.onVisibilityChanged = { [weak self] _ in self?.scheduler.reschedule() }
            window = controller
        }
        window?.present(tab)
        // A fresh reading for the sidebar and the running session, rather than
        // whatever the window last saw before it was closed.
        let snapshot = engine.snapshot
        window?.apply(snapshot, formatter: settings.timeFormatter, live: liveSession(snapshot))
    }

    /// The menu bar item's left click: the window if it is not what the user
    /// is looking at, and away with it if it is. Behind another app's window,
    /// on another Space or on another display counts as not looking — that
    /// click wants it brought here, not shut.
    func toggleWindow() {
        if let window, window.isFrontmost {
            window.close()
        } else {
            showWindow()
        }
    }

    private func makeHistory() -> HistoryModel {
        HistoryModel(calendar: historyCalendar(),
                     threshold: settings.thresholds.hudShow,
                     thresholdMinutes: settings.showHUDAfterMinutes,
                     loadEvents: { [eventLog] in eventLog.all() })
    }

    private func historyCalendar() -> HistoryCalendar {
        HistoryCalendar(boundary: DayBoundary(dayStartHour: settings.thresholds.dayStartHour,
                                              wallClock: wallClock))
    }

    /// The session the engine is counting, in History's terms. `nil` between
    /// sessions — on a break the engine has already closed it, and the log
    /// has the closing.
    private func liveSession(_ snapshot: EngineSnapshot) -> WorkSession? {
        guard let start = engine.sessionStartedWall, snapshot.continuousWorkSeconds > 0 else { return nil }
        let now = wallClock.now()
        return WorkSession(start: start, end: max(start, now),
                           seconds: snapshot.continuousWorkSeconds, isLive: true)
    }

    private func settingsChanged() {
        engine.displayGranularity = settings.showSeconds ? 1 : 60
        engine.thresholds = settings.thresholds
        engine.excludedBundleIDs = settings.excludedBundleIDs
        scheduler.reschedule()
        menuBar.setShowsTime(settings.showMenuBarTime)
        menuBar.setVisible(settings.showMenuBarItem)
        menuBar.apply(engine.snapshot)
        // No `refreshMaterial()` here any more. Nothing in this window can
        // change what the pill is made of — that is the system's Reduce
        // Transparency setting alone, and `HUDController` rebuilds on its
        // notification by itself.
        hud.apply(engine.snapshot, formatter: settings.timeFormatter)
        window?.history.configure(calendar: historyCalendar(),
                                  threshold: settings.thresholds.hudShow,
                                  thresholdMinutes: settings.showHUDAfterMinutes)
        let snapshot = engine.snapshot
        window?.apply(snapshot, formatter: settings.timeFormatter, live: liveSession(snapshot))
    }
}
