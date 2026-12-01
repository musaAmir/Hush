import XCTest
@testable import HushCore

final class ShakeDetectorTests: XCTestCase {
    private let shake: [Double] = [18, 18, 18, -18, -18, -18, 18, 18, 18]

    func testShakeRequiresAlternatingSweepsAndDoesNotRepeatDuringCooldown() {
        var detector = ShakeDetector()
        XCTAssertEqual(detections(shake, with: &detector), [8])
        XCTAssertTrue(detections(shake, with: &detector, start: 0.3).isEmpty)
        XCTAssertEqual(detections(shake, with: &detector, start: 1.2), [8])
    }

    func testSensitivityChangesHowFarThePointerMustTravel() {
        var detector = ShakeDetector()
        detector.sensitivity = .low
        XCTAssertTrue(detections(shake, with: &detector).isEmpty)
        detector.reset()
        detector.sensitivity = .high
        XCTAssertEqual(detections(shake, with: &detector, start: 1), [7])
    }

    func testSlowMovementJitterAndDiagonalsDoNotToggleHush() {
        var detector = ShakeDetector()
        XCTAssertTrue(detections(shake, with: &detector, interval: 0.2).isEmpty)
        let jitter = Array(repeating: [6.0, -6.0], count: 8).flatMap { $0 }
        let directionChanges = jitter + [-18, -18, -18, 18, 18, 18]
        XCTAssertTrue(detections(directionChanges, with: &detector, start: 3).isEmpty)
        XCTAssertTrue(detections(shake, with: &detector, start: 4, vertical: 17).isEmpty)
    }

    private func detections(_ motions: [Double], with detector: inout ShakeDetector, start: Double = 0, interval: Double = 0.025, vertical: Double = 1) -> [Int] {
        motions.enumerated().compactMap { index, motion in
            detector.sample(deltaX: motion, deltaY: vertical, time: start + Double(index) * interval) ? index : nil
        }
    }
}
