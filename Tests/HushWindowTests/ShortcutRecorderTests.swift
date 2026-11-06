import AppKit
import XCTest
import HushCore
@testable import Hush

final class ShortcutRecorderTests: XCTestCase {
    @MainActor
    func testSettingsRefreshKeepsThePromptWhileRecording() {
        _ = NSApplication.shared
        let recorder = ShortcutRecorder(shortcut: .defaultToggle)
        defer { recorder.stop() }
        recorder.performClick(nil)
        XCTAssertEqual(recorder.title, "Press shortcut…")
        // Settings reassigns every recorder's shortcut whenever it refreshes.
        recorder.shortcut = .defaultToggle
        XCTAssertEqual(recorder.title, "Press shortcut…")
        let updated = KeyboardShortcut(keyCode: 40, modifiers: KeyboardShortcut.command | KeyboardShortcut.shift, keyName: "K")
        recorder.shortcut = updated
        recorder.stop()
        XCTAssertEqual(recorder.title, updated.display, "Stopping must show the latest shortcut")
    }
}
