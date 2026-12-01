import AppKit
import QuartzCore
import ServiceManagement
import UniformTypeIdentifiers
import HushCore
import Sparkle
import SwiftUI

final class SettingsWindowController: NSWindowController, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate {
    var onEnabledChange: ((Bool) -> Void)?
    var onPause: ((Int?) -> Void)?
    var onChange: (() -> Void)?
    var onShortcutChange: ((ShortcutAction, HushCore.KeyboardShortcut?) -> String?)?
    var onRecordingChange: ((Bool) -> Void)?
    var onShowWelcome: (() -> Void)?
    var onClose: (() -> Void)?
    var onCheckForUpdates: (() -> Void)?
    private let settings: HushSettings
    private let updater: SPUUpdater
    private let tabs = NSTabView()
    private let navigation = NSTableView()
    private let sections: [(title: String, symbol: String, summary: String)] = [
        ("General", "gearshape", "Manage dimming, startup behavior, and window access."),
        ("Appearance", "circle.lefthalf.filled", "The active window stays sharp with either background effect."),
        ("Shortcuts", "command", "Control dimming from any app with a keyboard shortcut."),
        ("Exceptions", "square.stack", "Choose which apps suspend dimming when they’re active."),
        ("Gestures", "cursorarrow.motionlines", "Shake the cursor to toggle Hush or briefly clear the background."),
        ("About", "info.circle", "Find updates, replay the welcome tour, or get help.")
    ]
    private let status = NSTextField(wrappingLabelWithString: "")
    private let permission = NSTextField(wrappingLabelWithString: "")
    private let shortcutMessage = NSTextField(wrappingLabelWithString: "")
    private let generalMessage = NSTextField(wrappingLabelWithString: "")
    private let effectMessage = NSTextField(wrappingLabelWithString: "")
    private let enabledButton = NSSwitch()
    private let login = NSSwitch()
    private let requestAccessButton = NSButton(title: "Enable Accessibility…", target: nil, action: nil)
    private let effectCards = EffectCardsModel()
    private let gestureModifier = NSPopUpButton()
    private let gestureSensitivity = NSPopUpButton()
    private let gesturePeek = NSSwitch()
    private let intensity = NSSlider(value: 0.45, minValue: 0.05, maxValue: 0.85, target: nil, action: nil)
    private let blur = NSSlider(value: 0.62, minValue: 0, maxValue: 1, target: nil, action: nil)
    private let grain = NSSlider(value: 0, minValue: 0, maxValue: 1, target: nil, action: nil)
    private let pauseButton = NSButton(title: "Pause", target: nil, action: nil)
    private let resumeButton = NSButton(title: "Resume", target: nil, action: nil)
    private let pauseLength = NSPopUpButton()
    private let duration = NSSlider(value: 0.5, minValue: 0.05, maxValue: 2, target: nil, action: nil)
    private let durationLabel = NSTextField(labelWithString: "")
    private let intensityLabel = NSTextField(labelWithString: "")
    private let blurLabel = NSTextField(labelWithString: "")
    private let grainLabel = NSTextField(labelWithString: "")
    private let curve = NSPopUpButton()
    private let previewButton = NSButton(title: "Preview Fade", target: nil, action: nil)
    private let preview = FadePreviewView(frame: CGRect(x: 0, y: 0, width: 540, height: 160))
    private let fadePopover = NSPopover()
    private var recorders: [ShortcutAction: ShortcutRecorder] = [:]
    private let exclusionList = SettingsListView()
    // Width of a row inside a card; cards add 14pt padding on each side.
    private let width: CGFloat = 512
    private static let cardColor = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 1, alpha: 0.05) : NSColor(white: 0, alpha: 0.025)
    }

    private static let cardBorder = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 1, alpha: 0.09) : NSColor(white: 0, alpha: 0.09)
    }

    init(settings: HushSettings, updater: SPUUpdater) {
        self.settings = settings; self.updater = updater
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 800, height: 640), styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Hush Settings"; window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        window.toolbar = NSToolbar(identifier: "HushSettings")
        window.toolbarStyle = .unified
        window.contentMinSize = NSSize(width: 780, height: 480)
        super.init(window: window)
        window.delegate = self

        let sidebar = NSViewController(); sidebar.view = NSView()
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("section"))
        navigation.addTableColumn(column); navigation.headerView = nil
        navigation.style = .sourceList; navigation.rowHeight = 34
        navigation.intercellSpacing = NSSize(width: 0, height: 2)
        navigation.backgroundColor = .clear
        navigation.allowsEmptySelection = false; navigation.allowsMultipleSelection = false
        navigation.focusRingType = .none; navigation.delegate = self; navigation.dataSource = self
        navigation.setAccessibilityLabel("Settings sections")
        let mark = NSHostingView(rootView: HushMark(size: 31))
        let brand = NSStackView(views: [mark, label("Hush", size: 17, weight: .semibold)])
        brand.alignment = .centerY
        brand.spacing = 9
        brand.translatesAutoresizingMaskIntoConstraints = false
        sidebar.view.addSubview(brand)
        let navigationScroll = NSScrollView()
        navigationScroll.drawsBackground = false; navigationScroll.documentView = navigation
        navigationScroll.automaticallyAdjustsContentInsets = false
        navigationScroll.translatesAutoresizingMaskIntoConstraints = false; sidebar.view.addSubview(navigationScroll)
        NSLayoutConstraint.activate([
            brand.topAnchor.constraint(equalTo: sidebar.view.safeAreaLayoutGuide.topAnchor, constant: 15),
            brand.leadingAnchor.constraint(equalTo: sidebar.view.leadingAnchor, constant: 19),
            mark.widthAnchor.constraint(equalToConstant: 31),
            mark.heightAnchor.constraint(equalToConstant: 31),
            navigationScroll.topAnchor.constraint(equalTo: brand.bottomAnchor, constant: 17),
            navigationScroll.leadingAnchor.constraint(equalTo: sidebar.view.leadingAnchor),
            navigationScroll.trailingAnchor.constraint(equalTo: sidebar.view.trailingAnchor),
            navigationScroll.bottomAnchor.constraint(equalTo: sidebar.view.bottomAnchor, constant: -12)
        ])

        tabs.tabViewType = .noTabsNoBorder
        let pages = [general(), appearance(), shortcuts(), exceptions(), gestures(), about()]
        for (index, content) in pages.enumerated() {
            let scroll = NSScrollView(); scroll.drawsBackground = false; scroll.hasVerticalScroller = true
            let document = SettingsDocumentView()
            content.translatesAutoresizingMaskIntoConstraints = false; document.addSubview(content)
            scroll.documentView = document
            NSLayoutConstraint.activate([
                document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
                content.widthAnchor.constraint(equalToConstant: width + 28),
                content.centerXAnchor.constraint(equalTo: document.centerXAnchor),
                content.topAnchor.constraint(equalTo: document.topAnchor, constant: 6),
                content.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -28)
            ])
            let item = NSTabViewItem(identifier: index); item.view = scroll; tabs.addTabViewItem(item)
        }
        let detail = NSViewController(); detail.view = tabs
        let split = NSSplitViewController()
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        sidebarItem.minimumThickness = 200; sidebarItem.maximumThickness = 230
        sidebarItem.canCollapse = false
        split.addSplitViewItem(sidebarItem)
        let detailItem = NSSplitViewItem(viewController: detail)
        detailItem.titlebarSeparatorStyle = .none
        split.addSplitViewItem(detailItem)
        window.contentViewController = split
        navigation.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        window.setContentSize(NSSize(width: 800, height: 640))
        window.center(); refreshAppearance()
        // Pages taller than the window otherwise open scrolled under the toolbar.
        window.layoutIfNeeded()
        for case let scroll as NSScrollView in tabs.tabViewItems.compactMap(\.view) {
            scroll.contentView.scroll(to: NSPoint(x: 0, y: -scroll.contentInsets.top))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func updateState(enabled: Bool, pausedUntil: Date?, trusted: Bool, warnings: [String]) {
        enabledButton.state = enabled ? .on : .off
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        pauseButton.isEnabled = trusted && enabled && pausedUntil == nil
        resumeButton.isHidden = pausedUntil == nil
        pauseButton.isHidden = pausedUntil != nil
        pauseLength.isHidden = pausedUntil != nil
        if !trusted && enabled { status.stringValue = "Hush will start once Accessibility is enabled." }
        else if let pausedUntil { status.stringValue = "Paused until \(pausedUntil.formatted(date: .omitted, time: .shortened))." }
        else { status.stringValue = enabled ? "Hush is on. Switch to another app to focus its window." : "Hush is off." }
        permission.stringValue = trusted ? "Accessibility is enabled." : "Enable Accessibility to follow windows in other apps."
        requestAccessButton.isHidden = trusted
        if !warnings.isEmpty { showMessage(warnings.joined(separator: "\n"), in: shortcutMessage) }
        for (action, recorder) in recorders where recorder.shortcut != settings.shortcut(for: action) {
            recorder.shortcut = settings.shortcut(for: action)
        }
    }
    func cancelRecording() { recorders.values.forEach { $0.stop() } }
    func windowDidResignKey(_ notification: Notification) { cancelRecording() }
    func windowWillClose(_ notification: Notification) { cancelRecording(); onClose?() }
    func numberOfRows(in tableView: NSTableView) -> Int { sections.count }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = NSTableCellView()
        let image = symbol(sections[row].symbol, size: 14)
        image.contentTintColor = .secondaryLabelColor
        let text = NSTextField(labelWithString: sections[row].title)
        text.font = .systemFont(ofSize: 13, weight: .medium)
        cell.textField = text
        [image, text].forEach { $0.translatesAutoresizingMaskIntoConstraints = false; cell.addSubview($0) }
        NSLayoutConstraint.activate([
            image.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
            image.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            image.widthAnchor.constraint(equalToConstant: 19),
            text.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: 8),
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            text.trailingAnchor.constraint(lessThanOrEqualTo: cell.trailingAnchor, constant: -8)
        ])
        return cell
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        let index = navigation.selectedRow
        guard sections.indices.contains(index), tabs.numberOfTabViewItems > index else { return }
        cancelRecording(); tabs.selectTabViewItem(at: index)
    }

    private func general() -> NSView {
        let stack = page(0)
        enabledButton.target = self; enabledButton.action = #selector(changeEnabled(_:))
        enabledButton.setAccessibilityLabel("Enable Hush")
        styleDetail(status)
        pauseLength.addItems(withTitles: PauseDuration.choices.map(\.title)); pauseLength.selectItem(at: 1)
        pauseLength.setAccessibilityLabel("Pause duration")
        pauseButton.target = self; pauseButton.action = #selector(pause)
        resumeButton.target = self; resumeButton.action = #selector(resume)
        let displayPicker = NSPopUpButton()
        setupPicker(displayPicker, titles: DisplayScope.allCases.map(\.title), selection: DisplayScope.allCases.firstIndex(of: settings.displayScope), label: "Display coverage", action: #selector(changeScope(_:)))
        stack.addArrangedSubview(group("Focus", [
            row(label("Enable Hush"), enabledButton),
            row(label("Take a break"), pauseLength, pauseButton, resumeButton),
            row(label("Display coverage"), displayPicker)
        ], footer: [status, detail("Active Display applies the effect where most of the focused window is visible.")]))

        let startup = NSPopUpButton(); startup.addItems(withTitles: ["Remember previous state", "Always turn Hush on", "Start with Hush off"])
        startup.selectItem(at: StartupBehavior.allCases.firstIndex(of: settings.startup) ?? 0)
        startup.setAccessibilityLabel("Hush at launch")
        startup.target = self; startup.action = #selector(changeStartup(_:))
        login.target = self; login.action = #selector(changeLogin(_:))
        login.setAccessibilityLabel("Launch Hush at login")
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        styleDetail(generalMessage)
        stack.addArrangedSubview(group("Startup", [row(label("Hush at launch"), startup), row(label("Launch Hush at login"), login)], footer: [generalMessage]))
        showMessage("", in: generalMessage)

        styleDetail(permission)
        requestAccessButton.target = self; requestAccessButton.action = #selector(requestAccess)
        let access = row(label("Window access"), requestAccessButton, NSButton(title: "Open System Settings", target: self, action: #selector(openAccess)))
        stack.addArrangedSubview(group("Accessibility", [access], footer: [permission, detail("Hush follows window events. It never records your screen or collects analytics.")]))
        return stack
    }
    private func appearance() -> NSView {
        let stack = page(1)
        effectCards.select = { [weak self] effect in
            guard let self, self.settings.effect != effect else { return }
            self.settings.effect = effect
            self.refreshAppearance()
            self.onChange?()
        }
        let cards = NSHostingView(rootView: EffectCards(model: effectCards))
        cards.widthAnchor.constraint(equalToConstant: width + 28).isActive = true
        cards.heightAnchor.constraint(equalToConstant: 154).isActive = true
        stack.addArrangedSubview(cards)

        let tintPicker = NSPopUpButton()
        setupPicker(tintPicker, titles: FocusTint.allCases.map(\.title), selection: FocusTint.allCases.firstIndex(of: settings.tint), label: "Tint", action: #selector(changeTint(_:)))
        styleDetail(effectMessage)
        stack.addArrangedSubview(group("Background", [
            effectSlider("Blur", symbol: "drop", slider: blur, value: blurLabel, action: #selector(changeBlur(_:))),
            effectSlider("Darkness", symbol: "moon", slider: intensity, value: intensityLabel, action: #selector(changeIntensity(_:))),
            effectSlider("Grain", symbol: "waveform", slider: grain, value: grainLabel, action: #selector(changeGrain(_:))),
            row(effectLabel("Tint", symbol: "paintpalette"), tintPicker)
        ], footer: [effectMessage]))

        let fade = NSSwitch(); fade.target = self; fade.action = #selector(changeFade(_:))
        fade.state = settings.fadesEnabled ? .on : .off; fade.setAccessibilityLabel("Enable fades")
        duration.target = self; duration.action = #selector(changeDuration(_:)); duration.isContinuous = true
        duration.doubleValue = settings.fadeDuration; duration.setAccessibilityLabel("Fade duration")
        duration.widthAnchor.constraint(equalToConstant: 240).isActive = true
        valueLabel(durationLabel)
        previewButton.target = self; previewButton.action = #selector(previewFade)
        curve.addItems(withTitles: ["Smooth", "Linear"]); curve.selectItem(at: settings.fadeCurve == .smooth ? 0 : 1)
        curve.setAccessibilityLabel("Transition curve")
        curve.target = self; curve.action = #selector(changeCurve(_:))
        stack.addArrangedSubview(group("Transitions", [
            row(label("Enable fades"), fade),
            row(label("Fade duration"), duration, durationLabel),
            row(label("Transition curve"), curve, previewButton)
        ], footer: [detail("The previous window fades into the background while the newly active window stays sharp. Hush respects Reduce Motion.")]))
        return stack
    }
    private func shortcuts() -> NSView {
        let stack = page(2)
        var rows: [NSView] = []
        for action in ShortcutAction.allCases {
            let recorder = ShortcutRecorder(shortcut: settings.shortcut(for: action))
            recorder.onChange = { [weak self] value in self?.onShortcutChange?(action, value) }
            recorder.onMessage = { [weak self] value in
                guard let self else { return }
                self.showMessage(value, in: self.shortcutMessage)
            }
            recorder.onRecordingChange = { [weak self] value in self?.onRecordingChange?(value) }
            recorder.setAccessibilityLabel("\(action.title) shortcut")
            recorders[action] = recorder
            let clear = NSButton(image: NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: nil) ?? NSImage(), target: self, action: #selector(clearShortcut(_:)))
            clear.isBordered = false; clear.contentTintColor = .tertiaryLabelColor
            clear.tag = ShortcutAction.allCases.firstIndex(of: action) ?? 0
            clear.setAccessibilityLabel("Clear \(action.title.lowercased()) shortcut")
            rows.append(row(label(action.title), recorder, clear))
        }
        styleDetail(shortcutMessage); shortcutMessage.isHidden = true
        stack.addArrangedSubview(group("Keyboard Shortcuts", rows, footer: [detail("Click a shortcut to record. Include Control, Option or Command. Press Escape to cancel or Delete to clear."), shortcutMessage]))
        let restore = row(label("Default toggle (⌃⌥D)"), NSButton(title: "Restore", target: self, action: #selector(defaultShortcut)))
        stack.addArrangedSubview(group("Defaults", [restore], footer: [detail("If a combination is unavailable, your previous shortcut is kept. Menu bar controls are always available.")]))
        return stack
    }
    private func exceptions() -> NSView {
        let stack = page(3)
        exclusionList.orientation = .vertical; exclusionList.alignment = .leading; exclusionList.spacing = 10
        let add = NSButton(title: "Add App…", target: self, action: #selector(addExclusion))
        add.image = NSImage(systemSymbolName: "plus", accessibilityDescription: nil); add.imagePosition = .imageLeading; add.setAccessibilityLabel("Add app to exceptions")
        stack.addArrangedSubview(group("Excluded Apps", [exclusionList], footer: [detail("Hush pauses while an excluded app is active and resumes when you switch away.")]))
        let actions = NSStackView(); actions.setViews([add], in: .trailing)
        actions.widthAnchor.constraint(equalToConstant: width + 28).isActive = true
        stack.addArrangedSubview(actions)
        refreshExclusions()
        return stack
    }
    private func gestures() -> NSView {
        let stack = page(4)
        let enabled = NSSwitch()
        enabled.state = settings.shakeEnabled ? .on : .off
        enabled.target = self; enabled.action = #selector(changeShakeEnabled(_:))
        enabled.setAccessibilityLabel("Cursor shake gestures")
        setupPicker(gestureModifier, titles: ShakeModifier.allCases.map(\.title), selection: ShakeModifier.allCases.firstIndex(of: settings.shakeModifier), label: "Modifier to toggle Hush", action: #selector(changeShakeModifier(_:)))
        setupPicker(gestureSensitivity, titles: ShakeSensitivity.allCases.map(\.title), selection: ShakeSensitivity.allCases.firstIndex(of: settings.shakeSensitivity), label: "Shake sensitivity", action: #selector(changeShakeSensitivity(_:)))
        gesturePeek.state = settings.shakePeekEnabled ? .on : .off
        gesturePeek.target = self; gesturePeek.action = #selector(changeShakePeek(_:))
        gesturePeek.setAccessibilityLabel("Hold Shift and shake to peek")
        stack.addArrangedSubview(group("Cursor Shake", [
            row(label("Enable cursor shake"), enabled),
            row(label("Modifier to toggle Hush"), gestureModifier),
            row(label("Sensitivity"), gestureSensitivity),
            row(label("Hold Shift and shake to peek"), gesturePeek)
        ], footer: [detail("Move the cursor quickly left and right. To peek, keep Shift held while you look behind the active window, then release it to restore the effect.")]))
        refreshGestureControls()
        return stack
    }

    private func refreshGestureControls() {
        gestureModifier.isEnabled = settings.shakeEnabled
        gestureSensitivity.isEnabled = settings.shakeEnabled
        gesturePeek.isEnabled = settings.shakeEnabled
    }

    private func setupPicker(_ picker: NSPopUpButton, titles: [String], selection: Int?, label: String, action: Selector) {
        picker.addItems(withTitles: titles)
        picker.selectItem(at: selection ?? 0)
        picker.setAccessibilityLabel(label)
        picker.target = self
        picker.action = action
    }

    private func about() -> NSView {
        let stack = page(5)
        let automatic = NSSwitch()
        automatic.target = self; automatic.action = #selector(changeAutomaticUpdates(_:))
        automatic.state = updater.automaticallyChecksForUpdates ? .on : .off
        automatic.setAccessibilityLabel("Check for updates automatically")
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        stack.addArrangedSubview(group("Updates", [
            row(label("Hush \(version)", weight: .medium), NSButton(title: "Check Now", target: self, action: #selector(checkForUpdates))),
            row(label("Check for updates automatically"), automatic)
        ], footer: [detail("Updates come from Hush releases on GitHub.")]))
        stack.addArrangedSubview(group("Help", [
            row(label("Welcome tour"), NSButton(title: "Replay Tour", target: self, action: #selector(replayTour))),
            row(label("Hush website"), NSButton(title: "Visit Website ↗", target: self, action: #selector(openWebsite))),
            row(label("Feedback and support"), NSButton(title: "Open GitHub Issues ↗", target: self, action: #selector(openIssues)))
        ]))
        stack.addArrangedSubview(group("Privacy", [
            row(detail("Window information stays on this Mac. Hush has no account, screen recording, or analytics. Automatic update checks can be turned off above."))
        ]))
        return stack
    }
    func refreshExclusions() {
        exclusionList.arrangedSubviews.forEach { exclusionList.removeArrangedSubview($0); $0.removeFromSuperview() }
        let values = settings.exclusions
        if values.isEmpty {
            let empty = vertical(spacing: 6); empty.alignment = .centerX
            empty.edgeInsets = NSEdgeInsets(top: 18, left: 0, bottom: 18, right: 0)
            empty.widthAnchor.constraint(equalToConstant: width).isActive = true
            let icon = symbol("square.dashed", size: 24); icon.contentTintColor = .tertiaryLabelColor
            empty.addArrangedSubview(icon)
            empty.addArrangedSubview(label("No excluded apps", weight: .medium))
            empty.addArrangedSubview(detail("The background effect applies in every app."))
            exclusionList.addArrangedSubview(empty)
        }
        for (index, app) in values.enumerated() {
            if index > 0 { exclusionList.addArrangedSubview(divider()) }
            let remove = NSButton(title: "Remove", target: self, action: #selector(removeExclusion(_:))); remove.tag = index
            let name = vertical(spacing: 2); name.addArrangedSubview(label(app.name)); name.addArrangedSubview(detail(app.bundleID))
            remove.setAccessibilityLabel("Remove \(app.name) from exceptions")
            let icon = NSImageView()
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) {
                icon.image = NSWorkspace.shared.icon(forFile: url.path)
            } else { icon.image = NSImage(systemSymbolName: "app", accessibilityDescription: nil) }
            icon.widthAnchor.constraint(equalToConstant: 26).isActive = true
            icon.heightAnchor.constraint(equalToConstant: 26).isActive = true
            name.setContentHuggingPriority(.defaultLow, for: .horizontal)
            let line = NSStackView(views: [icon, name, remove]); line.spacing = 10; line.alignment = .centerY
            line.distribution = .fill
            line.widthAnchor.constraint(equalToConstant: width).isActive = true
            exclusionList.addArrangedSubview(line)
        }
    }

    @objc private func changeEnabled(_ sender: NSSwitch) { onEnabledChange?(sender.state == .on) }
    @objc private func pause() {
        let index = pauseLength.indexOfSelectedItem
        guard PauseDuration.choices.indices.contains(index) else { return }
        onPause?(PauseDuration.choices[index].minutes)
    }
    @objc private func resume() { onPause?(nil) }
    @objc private func changeStartup(_ sender: NSPopUpButton) { settings.startup = StartupBehavior.allCases[sender.indexOfSelectedItem] }
    @objc private func changeScope(_ sender: NSPopUpButton) {
        settings.displayScope = DisplayScope.allCases[sender.indexOfSelectedItem]
        onChange?()
    }
    @objc private func changeTint(_ sender: NSPopUpButton) {
        settings.tint = FocusTint.allCases[sender.indexOfSelectedItem]
        refreshAppearance()
        onChange?()
    }
    @objc private func changeShakeEnabled(_ sender: NSSwitch) {
        settings.shakeEnabled = sender.state == .on
        refreshGestureControls()
        onChange?()
    }
    @objc private func changeShakeModifier(_ sender: NSPopUpButton) {
        settings.shakeModifier = ShakeModifier.allCases[sender.indexOfSelectedItem]
        onChange?()
    }
    @objc private func changeShakeSensitivity(_ sender: NSPopUpButton) {
        settings.shakeSensitivity = ShakeSensitivity.allCases[sender.indexOfSelectedItem]
        onChange?()
    }
    @objc private func changeShakePeek(_ sender: NSSwitch) {
        settings.shakePeekEnabled = sender.state == .on
        onChange?()
    }
    @objc private func changeBlur(_ sender: NSSlider) {
        settings.blurAmount = sender.doubleValue
        refreshAppearance()
        onChange?()
    }
    @objc private func changeGrain(_ sender: NSSlider) {
        settings.grainAmount = sender.doubleValue
        refreshAppearance()
        onChange?()
    }
    @objc private func changeIntensity(_ sender: NSSlider) { settings.intensity = sender.doubleValue; refreshAppearance(); onChange?() }
    @objc private func changeFade(_ sender: NSSwitch) { settings.fadesEnabled = sender.state == .on; refreshAppearance(); onChange?() }
    @objc private func changeDuration(_ sender: NSSlider) { settings.fadeDuration = sender.doubleValue; refreshAppearance(); onChange?() }
    @objc private func changeCurve(_ sender: NSPopUpButton) { settings.fadeCurve = sender.indexOfSelectedItem == 0 ? .smooth : .linear; refreshAppearance(); onChange?() }
    @objc private func previewFade() {
        if fadePopover.contentViewController == nil {
            let controller = NSViewController()
            controller.view = preview
            fadePopover.contentViewController = controller
            fadePopover.contentSize = preview.frame.size
            fadePopover.behavior = .transient
        }
        fadePopover.show(relativeTo: previewButton.bounds, of: previewButton, preferredEdge: .minY)
        preview.play(duration: settings.effectiveFadeDuration(reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion), curve: settings.fadeCurve)
    }
    func refreshAppearance() {
        intensity.doubleValue = settings.intensity
        blur.doubleValue = settings.blurAmount
        grain.doubleValue = settings.grainAmount
        intensityLabel.stringValue = settings.intensity.formatted(.percent.precision(.fractionLength(0)))
        blurLabel.stringValue = settings.blurAmount.formatted(.percent.precision(.fractionLength(0)))
        grainLabel.stringValue = settings.grainAmount.formatted(.percent.precision(.fractionLength(0)))
        durationLabel.stringValue = String(format: "%.2f s", settings.fadeDuration)
        duration.isEnabled = settings.fadesEnabled; curve.isEnabled = settings.fadesEnabled
        let workspace = NSWorkspace.shared
        previewButton.isEnabled = settings.effectiveFadeDuration(reduceMotion: workspace.accessibilityDisplayShouldReduceMotion) > 0
        let effect = settings.effect.respectingReduceTransparency(workspace.accessibilityDisplayShouldReduceTransparency)
        let look = BackdropAppearance(effect: settings.effect, tint: settings.tint, intensity: settings.intensity,
                                      blurAmount: settings.blurAmount, grainAmount: settings.grainAmount)
        if effectCards.appearance != look { effectCards.appearance = look }
        blur.isEnabled = effect == .blur
        showMessage(effect == settings.effect ? "" : "Reduce Transparency is on. Hush is using dimming.", in: effectMessage)
        var effectiveLook = look
        effectiveLook.effect = effect
        if preview.backdrop != effectiveLook { preview.backdrop = effectiveLook }
    }

    private func effectSlider(_ title: String, symbol: String, slider: NSSlider, value: NSTextField, action: Selector) -> NSView {
        slider.target = self
        slider.action = action
        slider.isContinuous = true
        slider.setAccessibilityLabel(title)
        slider.widthAnchor.constraint(equalToConstant: 240).isActive = true
        valueLabel(value)
        return row(effectLabel(title, symbol: symbol), slider, value)
    }

    private func effectLabel(_ title: String, symbol name: String) -> NSView {
        let icon = symbol(name, size: 12)
        icon.contentTintColor = .secondaryLabelColor
        icon.widthAnchor.constraint(equalToConstant: 17).isActive = true
        let text = NSStackView(views: [icon, label(title)])
        text.spacing = 7
        text.alignment = .centerY
        return text
    }

    @objc private func changeAutomaticUpdates(_ sender: NSSwitch) { updater.automaticallyChecksForUpdates = sender.state == .on }
    @objc private func checkForUpdates() { onCheckForUpdates?() }
    @objc private func replayTour() { onShowWelcome?() }
    @objc private func requestAccess() { AccessibilityAccess.request() }
    @objc private func openAccess() { AccessibilityAccess.openSystemSettings() }
    @objc private func openWebsite() { openLink("https://musaamir.github.io/Hush/") }
    @objc private func openIssues() { openLink("https://github.com/musaAmir/Hush/issues") }
    private func openLink(_ address: String) {
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }
    @objc private func changeLogin(_ sender: NSSwitch) {
        do {
            if sender.state == .on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            showMessage("", in: generalMessage)
        } catch { showMessage(error.localizedDescription, in: generalMessage) }
        sender.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }
    @objc private func clearShortcut(_ sender: NSButton) {
        cancelRecording()
        let action = ShortcutAction.allCases[sender.tag]
        showMessage(onShortcutChange?(action, nil) ?? "Shortcut cleared.", in: shortcutMessage)
        recorders[action]?.shortcut = settings.shortcut(for: action)
    }
    @objc private func defaultShortcut() {
        cancelRecording()
        showMessage(onShortcutChange?(.toggle, .defaultToggle) ?? "Default toggle restored.", in: shortcutMessage)
        recorders[.toggle]?.shortcut = settings.shortcut(for: .toggle)
    }
    @objc private func addExclusion() {
        guard let window else { return }
        let picker = NSOpenPanel(); picker.allowedContentTypes = [.applicationBundle]; picker.canChooseDirectories = false
        picker.canChooseFiles = true; picker.allowsMultipleSelection = true; picker.prompt = "Add Apps"
        picker.beginSheetModal(for: window) { [weak self] result in
            guard let self, result == .OK else { return }
            var values = self.settings.exclusions
            for url in picker.urls {
                guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { continue }
                let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String ?? url.deletingPathExtension().lastPathComponent
                values.append(ExcludedApplication(bundleID: id, name: name))
            }
            self.settings.exclusions = values; self.refreshExclusions(); self.onChange?()
        }
    }
    @objc private func removeExclusion(_ sender: NSButton) {
        var values = settings.exclusions
        guard values.indices.contains(sender.tag) else { return }
        values.remove(at: sender.tag); settings.exclusions = values; refreshExclusions(); onChange?()
    }

    private func vertical(spacing: CGFloat) -> NSStackView {
        let stack = NSStackView(); stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = spacing; return stack
    }
    private func row(_ views: NSView...) -> NSStackView {
        let stack = NSStackView(); stack.alignment = .centerY; stack.spacing = 10
        stack.distribution = .fill
        for (index, view) in views.enumerated() {
            stack.addArrangedSubview(view)
            if index == 0 && views.count > 1 {
                let spacer = NSView()
                spacer.setContentHuggingPriority(NSLayoutConstraint.Priority(1), for: .horizontal)
                spacer.setContentCompressionResistancePriority(NSLayoutConstraint.Priority(1), for: .horizontal)
                stack.addArrangedSubview(spacer)
            }
        }
        stack.widthAnchor.constraint(equalToConstant: width).isActive = true
        stack.heightAnchor.constraint(greaterThanOrEqualToConstant: 26).isActive = true
        return stack
    }
    private func showMessage(_ text: String, in field: NSTextField) {
        field.stringValue = text; field.isHidden = text.isEmpty
        // Collapse a footer whose only notes are empty messages.
        if let notes = field.superview as? NSStackView { notes.isHidden = notes.arrangedSubviews.allSatisfy(\.isHidden) }
    }
    private func page(_ index: Int) -> NSStackView {
        let stack = vertical(spacing: 23)
        let heading = vertical(spacing: 4)
        let title = label(sections[index].title, size: 26, weight: .semibold)
        heading.addArrangedSubview(title)
        heading.addArrangedSubview(detail(sections[index].summary))
        stack.addArrangedSubview(heading)
        return stack
    }
    // A bold heading, a rounded card of rows split by hairlines, then optional footnotes.
    private func group(_ title: String, _ rows: [NSView], footer: [NSView] = []) -> NSView {
        let section = vertical(spacing: 8)
        let heading = NSStackView(views: [label(title, weight: .semibold)])
        heading.edgeInsets = NSEdgeInsets(top: 0, left: 10, bottom: 0, right: 0)
        section.addArrangedSubview(heading)
        let box = NSBox(); box.boxType = .custom; box.titlePosition = .noTitle
        box.fillColor = Self.cardColor; box.borderColor = Self.cardBorder; box.borderWidth = 1
        box.cornerRadius = 15; box.contentViewMargins = .zero
        let contents = vertical(spacing: 10)
        for (index, view) in rows.enumerated() {
            if index > 0 { contents.addArrangedSubview(divider()) }
            contents.addArrangedSubview(view)
        }
        contents.translatesAutoresizingMaskIntoConstraints = false
        let interior = box.contentView!; interior.addSubview(contents)
        NSLayoutConstraint.activate([
            box.widthAnchor.constraint(equalToConstant: width + 28),
            contents.widthAnchor.constraint(equalToConstant: width),
            contents.leadingAnchor.constraint(equalTo: interior.leadingAnchor, constant: 14),
            contents.trailingAnchor.constraint(equalTo: interior.trailingAnchor, constant: -14),
            contents.topAnchor.constraint(equalTo: interior.topAnchor, constant: 10),
            contents.bottomAnchor.constraint(equalTo: interior.bottomAnchor, constant: -10)
        ])
        section.addArrangedSubview(box)
        if !footer.isEmpty {
            let notes = vertical(spacing: 4)
            notes.edgeInsets = NSEdgeInsets(top: 2, left: 10, bottom: 0, right: 10)
            footer.forEach { notes.addArrangedSubview($0) }
            section.addArrangedSubview(notes)
        }
        return section
    }
    private func divider() -> NSView {
        let line = NSBox(); line.boxType = .separator
        line.widthAnchor.constraint(equalToConstant: width).isActive = true
        return line
    }
    private func symbol(_ name: String, size: CGFloat) -> NSImageView {
        let view = NSImageView(image: NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage())
        view.symbolConfiguration = .init(pointSize: size, weight: .medium)
        view.contentTintColor = .controlAccentColor
        view.setAccessibilityElement(false)
        return view
    }
    private func valueLabel(_ field: NSTextField) {
        field.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular); field.textColor = .secondaryLabelColor
        field.alignment = .right; field.widthAnchor.constraint(equalToConstant: 48).isActive = true
    }
    private func label(_ text: String, size: CGFloat = 13, weight: NSFont.Weight = .regular) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text); label.font = .systemFont(ofSize: size, weight: weight); return label
    }
    private func detail(_ text: String) -> NSTextField { let label = NSTextField(wrappingLabelWithString: text); styleDetail(label); return label }
    private func styleDetail(_ label: NSTextField) { label.font = .systemFont(ofSize: 12); label.textColor = .secondaryLabelColor; label.preferredMaxLayoutWidth = width + 8 }

}

extension ShortcutAction {
    var title: String {
        switch self {
        case .toggle: "Toggle Hush"
        case .enable: "Turn Hush on"
        case .disable: "Turn Hush off"
        case .switchEffect: "Switch background effect"
        case .toggleAppException: "Include or exclude active app"
        }
    }
    var identifier: UInt32 {
        switch self { case .toggle: 1; case .enable: 2; case .disable: 3; case .switchEffect: 4; case .toggleAppException: 5 }
    }
}

private final class SettingsListView: NSStackView {
    override var isFlipped: Bool { true }
}

private final class SettingsDocumentView: NSView {
    override var isFlipped: Bool { true }
    override init(frame: NSRect) { super.init(frame: frame); translatesAutoresizingMaskIntoConstraints = false }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

private final class FadePreviewView: NSView {
    var backdrop = BackdropAppearance() {
        didSet { shade.apply(backdrop); setShade() }
    }
    private let shade = BackdropView(frame: NSRect(x: 0, y: 0, width: 241, height: 135), blendingMode: .withinWindow, cornerRadius: 13)
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 15
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor
        let gradient = CAGradientLayer()
        gradient.frame = bounds
        gradient.colors = [NSColor(srgbRed: 0.16, green: 0.23, blue: 0.15, alpha: 1).cgColor,
                           NSColor(srgbRed: 0.06, green: 0.10, blue: 0.08, alpha: 1).cgColor]
        gradient.startPoint = CGPoint(x: 0, y: 1)
        gradient.endPoint = CGPoint(x: 1, y: 0)
        layer?.addSublayer(gradient)

        let scene = NSView(frame: NSRect(x: 282, y: 13, width: 241, height: 135))
        addSubview(scene)
        scene.addSubview(Self.previewWindow(frame: NSRect(x: 3, y: 43, width: 143, height: 79), active: false))
        scene.addSubview(Self.previewWindow(frame: NSRect(x: 99, y: 4, width: 134, height: 82), active: false))
        shade.apply(backdrop)
        scene.addSubview(shade)
        scene.addSubview(Self.previewWindow(frame: NSRect(x: 45, y: 24, width: 153, height: 88), active: true))

        let title = NSTextField(labelWithString: "Focus preview")
        title.font = .systemFont(ofSize: 21, weight: .semibold)
        title.textColor = .white
        title.frame = NSRect(x: 20, y: 80, width: 248, height: 27)
        addSubview(title)
        let note = NSTextField(labelWithString: "The active window stays clear.")
        note.font = .systemFont(ofSize: 12)
        note.textColor = NSColor.white.withAlphaComponent(0.75)
        note.frame = NSRect(x: 21, y: 57, width: 248, height: 19)
        addSubview(note)
        setShade()
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Focus preview. The active window stays clear.")
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func previewWindow(frame: NSRect, active: Bool) -> NSView {
        let window = NSView(frame: frame)
        window.wantsLayer = true
        guard let layer = window.layer else { return window }
        let accent = NSColor(srgbRed: 0.77, green: 0.89, blue: 0.66, alpha: 1)
        layer.backgroundColor = (active ? NSColor(srgbRed: 0.19, green: 0.26, blue: 0.19, alpha: 1) : NSColor(srgbRed: 0.28, green: 0.35, blue: 0.29, alpha: 1)).cgColor
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = (active ? accent.withAlphaComponent(0.57) : NSColor.white.withAlphaComponent(0.27)).cgColor
        layer.shadowColor = NSColor.black.cgColor
        layer.shadowOpacity = active ? 0.35 : 0.12
        layer.shadowRadius = 9
        layer.shadowOffset = CGSize(width: 0, height: -4)
        for index in 0..<3 {
            let dot = CALayer()
            dot.frame = CGRect(x: 12 + index * 8, y: Int(frame.height) - 15, width: 4, height: 4)
            dot.cornerRadius = 2
            dot.backgroundColor = NSColor.white.withAlphaComponent(0.35).cgColor
            layer.addSublayer(dot)
        }
        let rule = CALayer()
        rule.frame = CGRect(x: 0, y: frame.height - 22, width: frame.width, height: 1)
        rule.backgroundColor = NSColor.white.withAlphaComponent(0.13).cgColor
        layer.addSublayer(rule)
        if active {
            let label = NSTextField(labelWithString: "Focused window")
            label.frame = NSRect(x: 12, y: 33, width: 130, height: 18)
            label.font = .systemFont(ofSize: 12, weight: .semibold)
            label.textColor = .white
            window.addSubview(label)
        }
        for (index, width) in [61, 43].enumerated() {
            let line = CALayer()
            line.frame = CGRect(x: 12, y: (active ? 25 : 41) - index * 7, width: width, height: 2)
            line.cornerRadius = 1
            line.backgroundColor = NSColor.white.withAlphaComponent(0.26).cgColor
            layer.addSublayer(line)
        }
        return window
    }
    private func setShade() {
        CATransaction.begin(); CATransaction.setDisableActions(true)
        shade.layer?.removeAnimation(forKey: "preview.fade"); shade.layer?.opacity = backdrop.opacity
        CATransaction.commit()
    }
    func play(duration: Double, curve: FadeCurve) {
        setShade()
        guard duration > 0 else { return }
        let animation = CABasicAnimation(keyPath: "opacity"); animation.fromValue = 0; animation.toValue = backdrop.opacity; animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: curve == .smooth ? .easeInEaseOut : .linear)
        shade.layer?.add(animation, forKey: "preview.fade")
    }
}
