import AppKit
import HushCore

final class CursorGestures {
    var onToggle: () -> Void = {}
    var onPeek: (Bool) -> Void = { _ in }

    private var detector = ShakeDetector()
    private var movementMonitor: Any?
    private var releaseMonitors: [Any] = []
    private var sleepObservers: [NSObjectProtocol] = []
    private var peekActive = false
    private var previousModifiers: NSEvent.ModifierFlags = []
    private var toggleModifier: NSEvent.ModifierFlags = []
    private var peekEnabled = false
    private static let gestureModifiers: NSEvent.ModifierFlags = [.shift, .control, .option, .command, .function]

    func configure(enabled: Bool, modifier: ShakeModifier, sensitivity: ShakeSensitivity, peek: Bool) {
        let nextModifier = Self.flags(for: modifier)
        if toggleModifier != nextModifier || detector.sensitivity != sensitivity || peekEnabled != peek {
            detector.reset()
            toggleModifier = nextModifier
            detector.sensitivity = sensitivity
            peekEnabled = peek
        }
        if !enabled { stop(); return }
        if !peek { cancelPeek() }
        guard movementMonitor == nil else { return }
        movementMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
            self?.moved(event)
        }
        guard movementMonitor != nil else { return }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            sleepObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.detector.reset()
                self?.cancelPeek()
            })
        }
    }

    func cancelPeek() {
        guard peekActive else { return }
        peekActive = false
        releaseMonitors.forEach(NSEvent.removeMonitor)
        releaseMonitors.removeAll()
        onPeek(false)
    }

    func stop() {
        if let movementMonitor { NSEvent.removeMonitor(movementMonitor) }
        movementMonitor = nil
        sleepObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        sleepObservers.removeAll()
        detector.reset()
        cancelPeek()
    }

    private func moved(_ event: NSEvent) {
        releaseIfNeeded(event)
        let modifiers = event.modifierFlags.intersection(Self.gestureModifiers)
        if previousModifiers != modifiers {
            previousModifiers = modifiers
            detector.reset()
        }
        guard !peekActive, modifiers == toggleModifier || (peekEnabled && modifiers == .shift) else { return }
        guard detector.sample(deltaX: event.deltaX, deltaY: event.deltaY, time: event.timestamp) else { return }
        if modifiers == .shift { beginPeek() }
        else { onToggle() }
    }

    private func beginPeek() {
        guard let global = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: { [weak self] in self?.releaseIfNeeded($0) }) else { return }
        releaseMonitors = [global]
        if let local = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: { [weak self] event in
            self?.releaseIfNeeded(event)
            return event
        }) {
            releaseMonitors.append(local)
        }
        peekActive = true
        onPeek(true)
    }

    private func releaseIfNeeded(_ event: NSEvent) {
        if !event.modifierFlags.contains(.shift) { cancelPeek() }
    }

    private static func flags(for modifier: ShakeModifier) -> NSEvent.ModifierFlags {
        switch modifier {
        case .none: []
        case .control: .control
        case .option: .option
        case .command: .command
        }
    }
}
