import AppKit
import HushCore
import Sparkle
import SwiftUI

@main enum HushApp {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSPopoverDelegate {
    private let settings = HushSettings()
    private let tracker = FocusTracker()
    private let dimmer = Dimmer()
    private let gestures = CursorGestures()
    // Checks the GitHub-hosted appcast (SUFeedURL in Info.plist) for new releases.
    private let updater = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    private var statusItem: NSStatusItem!
    private let controlPopover = NSPopover()
    private var controlPanel: ControlPanelModel?
    private var panelSizeObservation: NSKeyValueObservation?
    private var statusMenu: NSMenu!
    private var welcomeWindow: WelcomeWindowController?
    private var permissionTimer: Timer?
    private var trusted = false
    private var toggleItem: NSMenuItem!
    private var pauseItem: NSMenuItem!
    private var resumeItem: NSMenuItem!
    private var hotkeys: [ShortcutAction: GlobalHotkey] = [:]
    private var shortcutWarnings: [ShortcutAction: String] = [:]
    private var settingsWindow: SettingsWindowController?
    private var enabled = true
    private var peeking = false
    private var pausedUntil: Date?
    private var pauseTimer: Timer?
    private var recordingShortcut = false
    private var displayObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
            NSApp.terminate(nil); return
        }
        trusted = AccessibilityAccess.isGranted
        let needsWelcome = settings.prepareWelcomeForLaunch(accessibilityGranted: trusted)
        enabled = settings.enabledAtLaunch
        settings.enabled = enabled
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.autosaveName = "Hush"
        statusItem.button?.image = NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: "Hush")
        statusItem.button?.image?.isTemplate = true
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(showStatusPanel(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.setAccessibilityLabel("Hush")
        }
        statusMenu = makeStatusMenu()
        controlPopover.delegate = self
        controlPopover.behavior = .transient
        controlPopover.appearance = NSAppearance(named: .darkAqua)
        NSApp.mainMenu = mainMenu()
        tracker.shouldDimApplication = { [weak self] id in self?.settings.isExcluded(id) != true }
        tracker.onWindow = { [weak self] window, bounds in
            guard let self, self.enabled, self.pausedUntil == nil, !self.peeking else { return }
            self.dimmer.show(window: window, bounds: bounds)
        }
        tracker.onPermission = { [weak self] value in self?.updateAccess(value) }
        gestures.onToggle = { [weak self] in
            guard let self else { return }
            self.refreshAccess()
            if self.trusted { self.toggle() }
        }
        gestures.onPeek = { [weak self] value in
            if value { self?.refreshAccess() }
            self?.setPeeking(value)
        }
        displayObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.applyAppearance()
            self?.settingsWindow?.refreshAppearance()
            self?.syncControls()
        }
        // The tracker stops listening while paused, and a pause can end during sleep.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.endExpiredPause() }
        applyAppearance(); configureGestures(); registerShortcuts(); applyEnabled()
        if needsWelcome { showWelcome() }
    }
    func applicationWillTerminate(_ notification: Notification) {
        pauseTimer?.invalidate(); permissionTimer?.invalidate(); settingsWindow?.cancelRecording(); hotkeys.removeAll()
        gestures.onPeek = { _ in }; gestures.stop()
        tracker.stop(); dimmer.hide()
        if let displayObserver { NSWorkspace.shared.notificationCenter.removeObserver(displayObserver) }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if welcomeWindow != nil || !settings.hasSeenWelcome { showWelcome() }
        else { showSettings() }
        return false
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        endExpiredPause()
        refreshAccess(); syncControls(); tracker.refresh()
    }
    func applicationDidResignActive(_ notification: Notification) { settingsWindow?.cancelRecording() }
    func menuWillOpen(_ menu: NSMenu) { refreshAccess(); syncControls() }

    private func makeStatusMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        toggleItem = item("Turn Hush On", #selector(toggle))
        menu.addItem(toggleItem)
        pauseItem = NSMenuItem(title: "Pause Hush", action: nil, keyEquivalent: "")
        let pauses = NSMenu()
        pauses.autoenablesItems = false
        for duration in PauseDuration.choices {
            let choice = item(duration.title, #selector(pauseFromMenu(_:)))
            choice.tag = duration.minutes
            pauses.addItem(choice)
        }
        pauseItem.submenu = pauses
        menu.addItem(pauseItem)
        resumeItem = item("Resume Hush", #selector(resume))
        menu.addItem(resumeItem)
        menu.addItem(.separator())
        menu.addItem(item("Settings…", #selector(showSettings), key: ","))
        menu.addItem(item("Check for Updates…", #selector(checkForUpdates)))
        menu.addItem(item("Quit Hush", #selector(quit), key: "q"))
        return menu
    }

    @objc private func showStatusPanel(_ button: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            controlPopover.performClose(nil)
            statusMenu.popUp(positioning: nil, at: NSPoint(x: button.bounds.minX, y: button.bounds.maxY), in: button)
            return
        }
        if controlPopover.isShown { controlPopover.performClose(nil); return }
        guard button.window != nil else { return }
        refreshAccess()
        endExpiredPause()

        let frontApp = currentExternalApp()
        let model = ControlPanelModel(status: status(for: frontApp), targetApp: frontApp)
        if let frontApp {
            model.onToggleAppException = { [weak self] in self?.toggleException(for: frontApp) }
        }
        model.onToggle = { [weak self] in self?.toggle() }
        model.onPause = { [weak self] in self?.pause(minutes: $0) }
        model.onEffectChange = { [weak self] in self?.changeEffect($0) }
        model.onIntensityChange = { [weak self] value in
            guard let self else { return }
            self.settings.intensity = value
            self.applyAppearance()
            self.settingsWindow?.refreshAppearance()
            self.syncControls()
        }
        model.onSetup = { [weak self] in self?.showAccessibilitySetup() }
        model.onSettings = { [weak self] in self?.showSettings() }
        model.onCheckForUpdates = { [weak self] in self?.checkForUpdates() }
        model.onQuit = { [weak self] in self?.quit() }
        model.onClose = { [weak self] in self?.controlPopover.performClose(nil) }
        controlPanel = model

        let hosting = NSHostingController(rootView: ControlPanel(model: model))
        hosting.sizingOptions = [.preferredContentSize]
        hosting.view.appearance = controlPopover.appearance
        controlPopover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        controlPopover.contentViewController = hosting
        controlPopover.contentSize = hosting.sizeThatFits(in: NSSize(width: 340, height: 1_000))
        panelSizeObservation = hosting.observe(\.preferredContentSize, options: .new) { [weak self] _, change in
            guard let self, let size = change.newValue, size.width > 0, size.height > 0,
                  self.controlPopover.contentSize != size else { return }
            self.controlPopover.contentSize = size
        }
        controlPopover.show(relativeTo: button.bounds, of: button, preferredEdge: .maxY)
        updatePermissionMonitoring()
    }

    func popoverDidClose(_ notification: Notification) {
        panelSizeObservation = nil
        controlPanel = nil
        updatePermissionMonitoring()
    }

    // The app menu is visible while Welcome or Settings is open.
    private func mainMenu() -> NSMenu {
        let main = NSMenu()
        let app = NSMenu(title: "Hush")
        app.addItem(item("Settings…", #selector(showSettings), key: ","))
        app.addItem(item("Check for Updates…", #selector(checkForUpdates)))
        app.addItem(.separator())
        app.addItem(item("Quit Hush", #selector(quit), key: "q"))
        let window = NSMenu(title: "Window")
        window.addItem(NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        window.addItem(NSMenuItem(title: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        for submenu in [app, window] {
            let entry = NSMenuItem(title: submenu.title, action: nil, keyEquivalent: ""); entry.submenu = submenu; main.addItem(entry)
        }
        return main
    }
    private func item(_ title: String, _ selector: Selector, key: String = "") -> NSMenuItem {
        let value = NSMenuItem(title: title, action: selector, keyEquivalent: key); value.target = self; return value
    }
    @objc private func toggle() { setEnabled(!enabled || pausedUntil != nil) }
    private func setEnabled(_ value: Bool) {
        enabled = value; settings.enabled = value
        pauseTimer?.invalidate(); pauseTimer = nil; pausedUntil = nil
        gestures.cancelPeek()
        applyEnabled()
        if enabled && !AccessibilityAccess.isGranted { showAccessibilitySetup() }
    }
    private func applyEnabled() {
        if enabled && pausedUntil == nil { tracker.start() }
        else { tracker.stop(); dimmer.hide(animated: true) }
        syncControls()
    }
    private func applyAppearance() {
        let workspace = NSWorkspace.shared
        dimmer.fadeCurve = settings.fadeCurve
        dimmer.fadeDuration = settings.effectiveFadeDuration(reduceMotion: workspace.accessibilityDisplayShouldReduceMotion)
        dimmer.appearance = BackdropAppearance(effect: settings.effect.respectingReduceTransparency(workspace.accessibilityDisplayShouldReduceTransparency),
                                                tint: settings.tint, intensity: settings.intensity,
                                                blurAmount: settings.blurAmount, grainAmount: settings.grainAmount)
        if dimmer.displayScope != settings.displayScope {
            dimmer.displayScope = settings.displayScope
            tracker.setTracksWindowMovement(dimmer.displayScope == .activeDisplay)
        }
    }

    private func configureGestures() {
        gestures.configure(enabled: trusted && settings.shakeEnabled, modifier: settings.shakeModifier,
                           sensitivity: settings.shakeSensitivity, peek: settings.shakePeekEnabled)
    }

    private func setPeeking(_ requested: Bool) {
        let value = requested && trusted && enabled && pausedUntil == nil
        guard value != peeking else { return }
        peeking = value
        if value { dimmer.hide(animated: true) }
        else { tracker.refresh() }
        syncControls()
    }

    private func changeEffect(_ effect: FocusEffect) {
        settings.effect = effect
        applyAppearance()
        settingsWindow?.refreshAppearance()
        syncControls()
    }
    @objc private func pauseFromMenu(_ sender: NSMenuItem) { pause(minutes: sender.tag) }
    @objc private func resume() { pause(minutes: nil) }
    private func pause(minutes: Int?) {
        pauseTimer?.invalidate(); pauseTimer = nil
        if let minutes, enabled {
            pausedUntil = Date().addingTimeInterval(Double(minutes) * 60)
            let timer = Timer(timeInterval: Double(minutes) * 60, repeats: false) { [weak self] _ in self?.pause(minutes: nil) }
            RunLoop.main.add(timer, forMode: .common); pauseTimer = timer
        } else { pausedUntil = nil }
        gestures.cancelPeek()
        applyEnabled()
    }
    private var availableToggleShortcut: String? {
        shortcutWarnings[.toggle] == nil ? settings.shortcut(for: .toggle)?.display : nil
    }

    private func status(for app: ExcludedApplication?) -> HushStatus {
        HushStatus(enabled: enabled, pausedUntil: pausedUntil, trusted: trusted,
                   intensity: settings.intensity, blurAmount: settings.blurAmount, effect: settings.effect, renderedEffect: dimmer.appearance.effect,
                   tint: settings.tint, peeking: peeking, shortcut: availableToggleShortcut,
                   targetAppIsExcluded: settings.isExcluded(app?.bundleID))
    }

    private func refreshAccess() { updateAccess(AccessibilityAccess.isGranted) }

    private func updateAccess(_ value: Bool) {
        guard trusted != value else { return }
        trusted = value
        configureGestures()
        syncControls()
        tracker.refresh()
    }

    private func updatePermissionMonitoring() {
        if settingsWindow != nil || welcomeWindow != nil || controlPopover.isShown {
            guard permissionTimer == nil else { return }
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.refreshAccess() }
            timer.tolerance = 0.2
            RunLoop.main.add(timer, forMode: .common)
            permissionTimer = timer
        } else {
            permissionTimer?.invalidate()
            permissionTimer = nil
        }
    }

    private func endExpiredPause() {
        if PauseSchedule.hasEnded(until: pausedUntil, now: Date()) { pause(minutes: nil) }
    }

    private func syncControls() {
        let status = status(for: controlPanel?.targetApp)
        toggleItem?.title = enabled && pausedUntil == nil ? "Turn Hush Off" : "Turn Hush On"
        pauseItem?.isEnabled = status.mode == .active || status.mode == .peeking
        resumeItem?.isHidden = pausedUntil == nil
        statusItem?.button?.toolTip = "Hush · \(status.title)"
        if let controlPanel, controlPanel.status != status { controlPanel.status = status }
        welcomeWindow?.updateAccess(trusted)
        settingsWindow?.updateState(enabled: enabled, pausedUntil: pausedUntil, trusted: trusted, warnings: ShortcutAction.allCases.compactMap { shortcutWarnings[$0] })
    }
    private func currentExternalApp() -> ExcludedApplication? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let id = app.bundleIdentifier, let name = app.localizedName else { return nil }
        return ExcludedApplication(bundleID: id, name: name)
    }

    private func toggleException(for app: ExcludedApplication) {
        var exclusions = settings.exclusions
        if exclusions.contains(where: { $0.bundleID == app.bundleID }) {
            exclusions.removeAll { $0.bundleID == app.bundleID }
        } else {
            exclusions.append(app)
        }
        settings.exclusions = exclusions
        settingsWindow?.refreshExclusions()
        tracker.refresh()
        syncControls()
    }

    private func makeHotkey(_ shortcut: HushCore.KeyboardShortcut, action: ShortcutAction) -> GlobalHotkey {
        let hotkey = GlobalHotkey(shortcut: shortcut, id: action.identifier)
        hotkey.action = { [weak self] in
            guard let self else { return }
            switch action {
            case .toggle: self.toggle()
            case .enable: self.setEnabled(true)
            case .disable: self.setEnabled(false)
            case .switchEffect: self.changeEffect(self.settings.effect.alternate)
            case .toggleAppException:
                if let app = self.currentExternalApp() { self.toggleException(for: app) }
            }
        }
        return hotkey
    }
    private func registerShortcuts() {
        hotkeys.removeAll(); shortcutWarnings.removeAll()
        guard !recordingShortcut else { return }
        for action in ShortcutAction.allCases {
            guard let shortcut = settings.shortcut(for: action) else { continue }
            let hotkey = makeHotkey(shortcut, action: action)
            if hotkey.available { hotkeys[action] = hotkey }
            else { shortcutWarnings[action] = "\(action.title): \(shortcut.display) is unavailable. Choose another shortcut." }
        }
        syncControls()
    }
    private func changeShortcut(_ action: ShortcutAction, to shortcut: HushCore.KeyboardShortcut?) -> String? {
        if let shortcut {
            guard shortcut.isValid else { return "Include Control, Option or Command with your key." }
            if ShortcutAction.allCases.contains(where: { $0 != action && settings.shortcut(for: $0).map(shortcut.matches) == true }) {
                return "That shortcut is assigned to another Hush action. Choose a different combination."
            }
            if let previous = settings.shortcut(for: action), previous.matches(shortcut), hotkeys[action]?.available == true { return nil }
            let replacement = makeHotkey(shortcut, action: action)
            guard replacement.available else { return "That shortcut is already in use. Your previous shortcut was kept." }
            settings.setShortcut(shortcut, for: action)
            if !recordingShortcut { hotkeys[action] = replacement }
        } else { settings.setShortcut(nil, for: action); hotkeys.removeValue(forKey: action) }
        shortcutWarnings.removeValue(forKey: action)
        syncControls()
        return nil
    }
    @objc private func showSettings() {
        controlPopover.performClose(nil)
        if settingsWindow == nil {
            let controller = SettingsWindowController(settings: settings, updater: updater.updater)
            controller.onCheckForUpdates = { [weak self] in self?.checkForUpdates() }
            controller.onEnabledChange = { [weak self] in self?.setEnabled($0) }
            controller.onPause = { [weak self] in self?.pause(minutes: $0) }
            controller.onChange = { [weak self] in
                self?.applyAppearance()
                self?.configureGestures()
                self?.tracker.refresh()
                self?.syncControls()
            }
            controller.onShortcutChange = { [weak self] action, shortcut in self?.changeShortcut(action, to: shortcut) }
            controller.onRecordingChange = { [weak self] value in self?.recordingShortcut = value; self?.registerShortcuts() }
            controller.onShowWelcome = { [weak self] in self?.showWelcome() }
            controller.onClose = { [weak self] in
                self?.settingsWindow = nil
                self?.updateWindowPresence()
            }
            settingsWindow = controller
        }
        refreshAccess()
        syncControls()
        if let controller = settingsWindow { present(controller) }
    }

    private func showAccessibilitySetup() { showWelcome(startAtAccess: true) }

    private func showWelcome(startAtAccess: Bool = false) {
        controlPopover.performClose(nil)
        refreshAccess()
        if welcomeWindow == nil {
            let controller = WelcomeWindowController(trusted: trusted, shortcut: availableToggleShortcut, startAtAccess: startAtAccess)
            controller.onClose = { [weak self] in
                guard let self else { return }
                self.settings.hasSeenWelcome = true
                self.welcomeWindow = nil
                self.updateWindowPresence()
            }
            welcomeWindow = controller
        } else if startAtAccess {
            welcomeWindow?.showAccessStep()
        }
        if let controller = welcomeWindow { present(controller) }
    }

    private func present(_ controller: NSWindowController) {
        updateWindowPresence()
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    private func updateWindowPresence() {
        NSApp.setActivationPolicy(settingsWindow != nil || welcomeWindow != nil ? .regular : .accessory)
        updatePermissionMonitoring()
    }

    @objc private func checkForUpdates() {
        controlPopover.performClose(nil)
        NSApp.activate(ignoringOtherApps: true)
        updater.checkForUpdates(nil)
    }
    @objc private func quit() { NSApp.terminate(nil) }
}
