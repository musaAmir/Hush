import AppKit
import XCTest
import HushCore
@testable import Hush

final class DimmerLayeringTests: XCTestCase {
    @MainActor
    func testNativeBlurStaysBehindFocusAndCanFollowItToAnotherDisplay() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        guard let primary = NSScreen.screens.first else { throw XCTSkip("Requires a window server") }
        let secondary = NSScreen.screens.dropFirst().first
        let screen = secondary ?? primary
        let window = NSWindow(contentRect: CGRect(x: screen.frame.midX - 100, y: screen.frame.midY - 100, width: 200, height: 200),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(CGPoint(x: screen.frame.midX - 100, y: screen.frame.midY - 100))
        window.orderFrontRegardless()
        let dimmer = Dimmer()
        dimmer.displayScope = .activeDisplay
        dimmer.appearance = .init(effect: .blur, tint: .indigo, intensity: 0.64)
        defer { dimmer.hide(); window.close() }
        let target = FocusedWindow(number: window.windowNumber, level: window.level.rawValue)
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        dimmer.show(window: target)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        func visiblePanels() -> [DimmerPanel] { NSApp.windows.compactMap { $0 as? DimmerPanel }.filter(\.isVisible) }
        let panels = visiblePanels()
        XCTAssertEqual(panels.map(\.frame), [screen.frame])
        let panel = try XCTUnwrap(panels.first)
        let blur = try XCTUnwrap(panel.contentView?.subviews.first { $0 is NSVisualEffectView } as? NSVisualEffectView)
        XCTAssertEqual(blur.blendingMode, .behindWindow)
        XCTAssertEqual(blur.state, .active)
        XCTAssertTrue(panel.ignoresMouseEvents)
        XCTAssertFalse(panel.canBecomeKey)
        let info = try XCTUnwrap(CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]])
        let numbers = info.compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue }
        XCTAssertGreaterThan(try XCTUnwrap(numbers.firstIndex(of: panel.windowNumber)),
                             try XCTUnwrap(numbers.firstIndex(of: window.windowNumber)))

        if secondary != nil {
            window.setFrameOrigin(CGPoint(x: primary.frame.midX - 100, y: primary.frame.midY - 100))
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            dimmer.show(window: target)
            RunLoop.main.run(until: Date().addingTimeInterval(0.04))
            XCTAssertEqual(visiblePanels().map(\.frame), [primary.frame])
        }
        // Zero blur removes the material while grain remains available above the shade.
        dimmer.appearance = .init(effect: .blur, intensity: 0.33, blurAmount: 0, grainAmount: 0.4)
        let surface = try XCTUnwrap(visiblePanels().first?.contentView)
        XCTAssertFalse(surface.subviews.contains { $0 is NSVisualEffectView })
        let texture = try XCTUnwrap(surface.subviews.first { $0 is GrainView })
        XCTAssertEqual(try XCTUnwrap(texture.layer?.opacity), 0.10, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(surface.layer?.opacity), 1, accuracy: 0.001)

        dimmer.appearance = .init(effect: .dim, intensity: 0.33)
        XCTAssertFalse(surface.subviews.contains { $0 is NSVisualEffectView || $0 is GrainView })
        XCTAssertEqual(try XCTUnwrap(surface.layer?.opacity), 0.33, accuracy: 0.001)
    }

    @MainActor
    func testInterruptedFadeDoesNotHideNewFocusAndAnimationsStopWhenDone() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching()
        guard let screen = NSScreen.screens.first else { throw XCTSkip("Requires a window server") }
        let window = NSWindow(contentRect: CGRect(x: screen.frame.midX - 100, y: screen.frame.midY - 100, width: 200, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.orderFrontRegardless()
        let dimmer = Dimmer(); dimmer.fadeDuration = 0.08
        defer { dimmer.hide(); window.close() }
        let target = FocusedWindow(number: window.windowNumber, level: window.level.rawValue)
        dimmer.show(window: target)
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        let panels = NSApp.windows.compactMap { $0 as? DimmerPanel }.filter(\.isVisible)
        XCTAssertFalse(panels.isEmpty)
        XCTAssertTrue(panels.allSatisfy { $0.contentView?.layer?.animation(forKey: "hush.fade") != nil })
        dimmer.hide(animated: true)
        dimmer.show(window: target)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        XCTAssertTrue(panels.allSatisfy(\.isVisible), "Completion of the interrupted fade must not hide the new focus")
        XCTAssertTrue(panels.allSatisfy { $0.contentView?.layer?.animationKeys()?.isEmpty != false })
        for panel in panels { XCTAssertEqual(panel.contentView?.layer?.opacity ?? -1, 0.45, accuracy: 0.001) }
        dimmer.hide(animated: true)
        dimmer.fadeDuration = 0
        XCTAssertTrue(panels.allSatisfy { !$0.isVisible }, "Turning fades off must finish a pending fade-out immediately")
        dimmer.fadeDuration = 0.08
        dimmer.show(window: target)
        dimmer.hide(animated: true)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        XCTAssertTrue(panels.allSatisfy { !$0.isVisible })
    }

    @MainActor
    func testDimmingStaysBehindWindowWithoutFollowingItsFrame() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        guard let screen = NSScreen.screens.first else { throw XCTSkip("Requires a window server") }
        let frame = CGRect(x: screen.frame.midX - 220, y: screen.frame.midY - 140, width: 440, height: 280)
        let focused = NSWindow(contentRect: frame, styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        focused.isReleasedWhenClosed = false
        focused.orderFrontRegardless()
        let dimmer = Dimmer()
        defer { dimmer.hide(); focused.close() }
        dimmer.show(window: FocusedWindow(number: focused.windowNumber, level: focused.level.rawValue))
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        func assertWindowAboveDimmer(file: StaticString = #filePath, line: UInt = #line) throws {
            let info = try XCTUnwrap(CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]])
            let numbers = info.compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue }
            let focusedIndex = try XCTUnwrap(numbers.firstIndex(of: focused.windowNumber))
            let panels = NSApp.windows.compactMap { $0 as? DimmerPanel }.filter(\.isVisible)
            XCTAssertFalse(panels.isEmpty, file: file, line: line)
            for panel in panels {
                let panelIndex = try XCTUnwrap(numbers.firstIndex(of: panel.windowNumber))
                XCTAssertGreaterThan(panelIndex, focusedIndex,
                    "Dimming must sit behind the real window, so its native corners and fast dragging stay clear.", file: file, line: line)
            }
        }
        try assertWindowAboveDimmer()
        // A large drag and resize must work without any subsequent tracker update.
        focused.setFrame(frame.offsetBy(dx: 180, dy: -100).insetBy(dx: -70, dy: -40), display: true)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        try assertWindowAboveDimmer()
    }

    @MainActor
    func testBlurStaysOnTheSameBackdropThroughTheEndOfTheFocusFade() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching()
        guard let screen = NSScreen.screens.first else { throw XCTSkip("Requires a window server") }
        let x = screen.frame.midX, y = screen.frame.midY
        let first = makeFocusWindow(CGRect(x: x - 220, y: y - 150, width: 440, height: 300))
        let second = makeFocusWindow(CGRect(x: x - 70, y: y - 55, width: 170, height: 125))
        let dimmer = Dimmer()
        dimmer.displayScope = .activeDisplay
        dimmer.appearance = .init(effect: .blur)
        dimmer.fadeDuration = 0.22
        defer { dimmer.hide(); first.close(); second.close() }

        focus(first, with: dimmer)
        RunLoop.main.run(until: Date().addingTimeInterval(0.26))
        let shade = try XCTUnwrap(visibleDimmerPanels().first)
        let layer = try XCTUnwrap(shade.contentView?.layer)
        let material = try XCTUnwrap(shade.contentView?.subviews.first { $0 is NSVisualEffectView })
        focus(second, with: dimmer)
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        XCTAssertEqual(visibleDimmerPanels().map(\.windowNumber), [shade.windowNumber])
        try assertOrder(second, shade, first)
        let animatedRegion = try XCTUnwrap(layer.mask?.sublayers?.first { $0.animation(forKey: "hush.focusBlur") != nil })
        let fade = try XCTUnwrap(animatedRegion.animation(forKey: "hush.focusBlur") as? CABasicAnimation)
        XCTAssertEqual((fade.fromValue as? NSNumber)?.floatValue, 0)
        XCTAssertEqual((fade.toValue as? NSNumber)?.floatValue, 1)

        focus(first, with: dimmer)
        RunLoop.main.run(until: Date().addingTimeInterval(0.06))
        focus(second, with: dimmer)
        RunLoop.main.run(until: Date().addingTimeInterval(0.27))
        XCTAssertEqual(visibleDimmerPanels().map(\.windowNumber), [shade.windowNumber])
        XCTAssertTrue(shade.contentView?.subviews.contains { $0 === material } == true)
        XCTAssertNil(layer.mask)
        try assertOrder(second, shade, first)
    }

    @MainActor
    func testSwitchingFocusKeepsTheShadeAndFadesOnlyThePreviousWindow() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching()
        guard let screen = NSScreen.screens.first else { throw XCTSkip("Requires a window server") }
        let x = screen.frame.midX, y = screen.frame.midY
        let first = makeFocusWindow(CGRect(x: x - 220, y: y - 150, width: 440, height: 300))
        let second = makeFocusWindow(CGRect(x: x - 70, y: y - 55, width: 170, height: 125))
        let dimmer = Dimmer()
        dimmer.fadeDuration = 0.18
        defer { dimmer.hide(); first.close(); second.close() }
        first.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        dimmer.show(window: FocusedWindow(number: first.windowNumber, level: first.level.rawValue))
        RunLoop.main.run(until: Date().addingTimeInterval(0.24))
        let shades = NSApp.windows.compactMap { $0 as? DimmerPanel }.filter { $0.isVisible && $0.frame.size == screen.frame.size }
        XCTAssertFalse(shades.isEmpty)

        second.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        dimmer.show(window: FocusedWindow(number: second.windowNumber, level: second.level.rawValue))
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        for shade in shades {
            XCTAssertNil(shade.contentView?.layer?.animation(forKey: "hush.fade"), "The background keeps its existing effect")
            XCTAssertEqual(shade.contentView?.layer?.presentation()?.opacity ?? shade.contentView?.layer?.opacity ?? -1,
                           dimmer.appearance.opacity, accuracy: 0.001)
        }
        let veil = try XCTUnwrap(NSApp.windows.compactMap { $0 as? DimmerPanel }.first { $0.isVisible && $0.frame.size == first.frame.size })
        let fade = try XCTUnwrap(veil.contentView?.layer?.animation(forKey: "hush.fade") as? CABasicAnimation)
        XCTAssertEqual((fade.fromValue as? NSNumber)?.floatValue, 0)
        XCTAssertEqual((fade.toValue as? NSNumber)?.floatValue, dimmer.appearance.opacity)

        let duringTransition = try XCTUnwrap(CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]])
        let duringNumbers = duringTransition.compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue }
        let veilIndex = try XCTUnwrap(duringNumbers.firstIndex(of: veil.windowNumber))
        XCTAssertLessThan(try XCTUnwrap(duringNumbers.firstIndex(of: second.windowNumber)), veilIndex)
        XCTAssertLessThan(veilIndex, try XCTUnwrap(duringNumbers.firstIndex(of: first.windowNumber)))

        RunLoop.main.run(until: Date().addingTimeInterval(0.26))
        XCTAssertFalse(veil.isVisible)
        let info = try XCTUnwrap(CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]])
        let numbers = info.compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue }
        let secondIndex = try XCTUnwrap(numbers.firstIndex(of: second.windowNumber))
        let firstIndex = try XCTUnwrap(numbers.firstIndex(of: first.windowNumber))
        for shade in shades {
            let index = try XCTUnwrap(numbers.firstIndex(of: shade.windowNumber))
            XCTAssertGreaterThan(index, secondIndex); XCTAssertLessThan(index, firstIndex)
        }

        // Restart the reused panel at zero even if a previous fade is still in flight.
        first.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        dimmer.show(window: FocusedWindow(number: first.windowNumber, level: first.level.rawValue))
        RunLoop.main.run(until: Date().addingTimeInterval(0.06))
        second.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        dimmer.show(window: FocusedWindow(number: second.windowNumber, level: second.level.rawValue))
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        let restarted = try XCTUnwrap(veil.contentView?.layer?.animation(forKey: "hush.fade") as? CABasicAnimation)
        XCTAssertEqual((restarted.fromValue as? NSNumber)?.floatValue, 0)
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        XCTAssertFalse(veil.isVisible)
        let finalInfo = try XCTUnwrap(CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]])
        let finalNumbers = finalInfo.compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue }
        let finalFocusIndex = try XCTUnwrap(finalNumbers.firstIndex(of: second.windowNumber))
        for shade in shades {
            XCTAssertGreaterThan(try XCTUnwrap(finalNumbers.firstIndex(of: shade.windowNumber)), finalFocusIndex)
        }
    }

    @MainActor
    private func makeFocusWindow(_ frame: CGRect) -> NSWindow {
        let window = NSWindow(contentRect: frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(frame.origin)
        return window
    }

    @MainActor
    private func focus(_ window: NSWindow, with dimmer: Dimmer) {
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
        dimmer.show(window: FocusedWindow(number: window.windowNumber, level: window.level.rawValue))
    }

    @MainActor
    private func visibleDimmerPanels() -> [DimmerPanel] {
        NSApp.windows.compactMap { $0 as? DimmerPanel }.filter(\.isVisible)
    }

    @MainActor
    private func assertOrder(_ front: NSWindow, _ middle: NSWindow, _ back: NSWindow) throws {
        let windows = try XCTUnwrap(CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]])
        let numbers = windows.compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue }
        let index = try XCTUnwrap(numbers.firstIndex(of: middle.windowNumber))
        XCTAssertLessThan(try XCTUnwrap(numbers.firstIndex(of: front.windowNumber)), index)
        XCTAssertGreaterThan(try XCTUnwrap(numbers.firstIndex(of: back.windowNumber)), index)
    }

    @MainActor
    func testAppearanceChangeDuringFocusFadeStillMovesTheShadeAndRemovesTheVeil() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory); NSApp.finishLaunching()
        guard let screen = NSScreen.screens.first else { throw XCTSkip("Requires a window server") }
        func makeWindow(_ dx: CGFloat) -> NSWindow {
            let window = NSWindow(contentRect: CGRect(x: screen.frame.midX + dx, y: screen.frame.midY - 100, width: 200, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.orderFrontRegardless(); return window
        }
        let first = makeWindow(-260), second = makeWindow(60)
        let dimmer = Dimmer(); dimmer.fadeDuration = 0.08
        defer { dimmer.hide(); first.close(); second.close() }
        dimmer.show(window: FocusedWindow(number: first.windowNumber, level: first.level.rawValue))
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        let shades = NSApp.windows.compactMap { $0 as? DimmerPanel }.filter { $0.isVisible && $0.frame.size == screen.frame.size }
        XCTAssertFalse(shades.isEmpty)

        second.orderFrontRegardless()
        dimmer.show(window: FocusedWindow(number: second.windowNumber, level: second.level.rawValue))
        // An accessibility display option changing mid-fade reapplies the appearance.
        dimmer.appearance = .init(effect: .dim, intensity: 0.5)
        RunLoop.main.run(until: Date().addingTimeInterval(0.25))
        XCTAssertFalse(NSApp.windows.compactMap { $0 as? DimmerPanel }.contains { $0.isVisible && $0.frame.size == first.frame.size },
                       "The veil over the previous window must not be left behind")
        let info = try XCTUnwrap(CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]])
        let numbers = info.compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue }
        let secondIndex = try XCTUnwrap(numbers.firstIndex(of: second.windowNumber))
        let firstIndex = try XCTUnwrap(numbers.firstIndex(of: first.windowNumber))
        for shade in shades {
            let index = try XCTUnwrap(numbers.firstIndex(of: shade.windowNumber))
            XCTAssertGreaterThan(index, secondIndex); XCTAssertLessThan(index, firstIndex)
        }
    }
}
