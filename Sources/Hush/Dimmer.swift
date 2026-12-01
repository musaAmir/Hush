import AppKit
import QuartzCore
import HushCore

final class DimmerPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class Dimmer {
    private var panels: [DimmerPanel] = []
    private var veil: DimmerPanel?
    private var focusedWindow: FocusedWindow?
    private var transitionID = 0
    var fadeDuration: Double = 0 {
        didSet {
            if fadeDuration <= 0 {
                finishBlurFades()
                if focusedWindow == nil { hide() }
                else if let focusedWindow {
                    transitionID += 1; veil?.orderOut(nil); place(below: focusedWindow)
                    animate(to: appearance.opacity, duration: 0)
                }
            }
        }
    }
    var fadeCurve: FadeCurve = .smooth
    var displayScope: DisplayScope = .allDisplays
    var appearance = BackdropAppearance() {
        didSet {
            guard oldValue != appearance else { return }
            for panel in panels { (panel.contentView as? BackdropView)?.apply(appearance) }
            if let focusedWindow, veil?.isVisible == true {
                transitionID += 1
                place(below: focusedWindow)
                veil?.orderOut(nil)
            }
            if appearance.effect == .blur {
                veil?.close()
                veil = nil
            } else {
                (veil?.contentView as? BackdropView)?.apply(appearance)
            }
            if focusedWindow != nil, oldValue.opacity != appearance.opacity || oldValue.effect != appearance.effect {
                animate(to: appearance.opacity, duration: min(fadeDuration, 0.15))
            }
        }
    }

    func hide(animated: Bool = false) {
        transitionID += 1
        let token = transitionID
        focusedWindow = nil
        veil?.orderOut(nil)
        guard animated, fadeDuration > 0, panels.contains(where: \.isVisible) else {
            animate(to: 0, duration: 0)
            panels.forEach { $0.orderOut(nil) }
            finishBlurFades()
            return
        }
        animate(to: 0, duration: fadeDuration) { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.transitionID == token, self.focusedWindow == nil else { return }
                self.panels.forEach { $0.orderOut(nil) }
                self.finishBlurFades()
            }
        }
    }

    func show(window: FocusedWindow?, bounds: CGRect? = nil) {
        guard let window, window.number > 0, window.level >= 0, window.level < 24 else { hide(animated: true); return }
        let screenFrames = NSScreen.screens.map(\.frame)
        let frames: [CGRect]
        if displayScope == .activeDisplay, screenFrames.count > 1 {
            let windowFrame = bounds.flatMap(Self.appKitFrame) ?? Self.frame(of: window)
            guard let windowFrame, let index = FocusGeometry.displayIndex(for: windowFrame, in: screenFrames) else {
                hide(animated: true)
                return
            }
            frames = [screenFrames[index]]
        } else {
            frames = screenFrames
        }
        let screensChanged = panels.map(\.frame) != frames
        if screensChanged {
            panels.forEach { $0.close() }
            panels = frames.map { makePanel(frame: $0) }
        }
        guard screensChanged || focusedWindow != window || panels.contains(where: { !$0.isVisible }) else { return }
        transitionID += 1
        let token = transitionID
        let target = appearance.opacity
        let previous = focusedWindow
        let settled = !screensChanged && previous != nil && panels.allSatisfy(\.isVisible)
        focusedWindow = window
        veil?.orderOut(nil)
        finishBlurFades()
        // Only animate a previous window that is still below the new focus.
        if settled, let previous, fadeDuration > 0, let frame = Self.frame(of: previous, behind: window) {
            if appearance.effect == .blur {
                // The same full-display blur supplies every frame, including the settled one.
                for panel in panels {
                    (panel.contentView as? BackdropView)?.fadeBlur(in: panel.convertFromScreen(frame),
                                                                 duration: fadeDuration, curve: fadeCurve)
                }
                place(below: window)
                return
            }
            place(below: previous)
            let veil = self.veil ?? makePanel(frame: frame, cornerRadius: 10)
            self.veil = veil
            veil.setFrame(frame, display: false)
            veil.level = NSWindow.Level(rawValue: previous.level)
            animate(to: 0, duration: 0, layers: [veil])
            veil.order(.above, relativeTo: previous.number)
            animate(to: target, duration: fadeDuration, layers: [veil], startingAt: 0) { [weak self] in
                DispatchQueue.main.async {
                    guard let self, self.transitionID == token else { return }
                    self.place(below: window); veil.orderOut(nil)
                }
            }
            return
        }
        // Reset only when the shade first appears, never during window movement or resizing.
        // The real window stays above the shade throughout the fade.
        if !settled { animate(to: 0, duration: 0) }
        place(below: window)
        if !settled { animate(to: target, duration: fadeDuration) }
    }

    private func finishBlurFades() {
        for panel in panels { (panel.contentView as? BackdropView)?.finishBlurFade() }
    }

    private func place(below window: FocusedWindow) {
        for panel in panels {
            panel.level = NSWindow.Level(rawValue: window.level)
            panel.order(.below, relativeTo: window.number)
        }
    }

    private func makePanel(frame: CGRect, cornerRadius: CGFloat = 0) -> DimmerPanel {
        let panel = DimmerPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.setFrame(frame, display: false)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.animationBehavior = .none
        panel.backgroundColor = .clear; panel.isOpaque = false
        panel.hasShadow = false; panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        let backdrop = BackdropView(frame: CGRect(origin: .zero, size: frame.size), cornerRadius: cornerRadius)
        backdrop.apply(appearance)
        panel.contentView = backdrop
        panel.setAccessibilityElement(false)
        return panel
    }

    // Window Server bounds (top-left origin) converted to AppKit screen coordinates.
    private static func frame(of window: FocusedWindow, behind foreground: FocusedWindow? = nil) -> CGRect? {
        let options: CGWindowListOption = foreground == nil ? .optionIncludingWindow : [.optionOnScreenBelowWindow, .excludeDesktopElements]
        let reference = CGWindowID(foreground?.number ?? window.number)
        guard let windows = CGWindowListCopyWindowInfo(options, reference) as? [[String: Any]],
              let info = windows.first(where: { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue == window.number }),
              info[kCGWindowIsOnscreen as String] as? Bool == true,
              foreground == nil || (info[kCGWindowLayer as String] as? NSNumber)?.intValue == window.level,
              let bounds = info[kCGWindowBounds as String] as? NSDictionary,
              let rect = CGRect(dictionaryRepresentation: bounds) else { return nil }
        return appKitFrame(rect)
    }

    private static func appKitFrame(_ rect: CGRect) -> CGRect? {
        guard let primary = NSScreen.screens.first else { return nil }
        return CGRect(x: rect.minX, y: primary.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
    }

    private func animate(to value: Float, duration: Double, layers panels: [DimmerPanel]? = nil,
                         startingAt start: Float? = nil, completion: (() -> Void)? = nil) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if duration > 0 { CATransaction.setCompletionBlock(completion) }
        for panel in panels ?? self.panels {
            guard let layer = panel.contentView?.layer else { continue }
            let current = start ?? layer.presentation()?.opacity ?? layer.opacity
            layer.removeAnimation(forKey: "hush.fade")
            layer.opacity = value
            if duration > 0 {
                let animation = CABasicAnimation(keyPath: "opacity")
                animation.fromValue = current; animation.toValue = value
                animation.duration = duration
                animation.timingFunction = CAMediaTimingFunction(name: fadeCurve == .smooth ? .easeInEaseOut : .linear)
                layer.add(animation, forKey: "hush.fade")
            }
        }
        CATransaction.commit()
        if duration <= 0 { completion?() }
    }
}
