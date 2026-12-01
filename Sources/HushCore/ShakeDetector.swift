import Foundation

public struct ShakeDetector {
    public var sensitivity: ShakeSensitivity = .medium

    private var lastSample: TimeInterval?
    private var lastShake: TimeInterval?
    private var gestureStart: TimeInterval?
    private var direction = 0.0
    private var travel = 0.0
    private var verticalTravel = 0.0
    private var reversals = 0
    private var reverseTravel = 0.0

    public init() {}

    /// Looks for three deliberate horizontal sweeps. Small reversals during one sweep are ignored.
    public mutating func sample(deltaX: Double, deltaY: Double, time: TimeInterval) -> Bool {
        guard deltaX.isFinite, deltaY.isFinite, time.isFinite else { reset(); return false }
        if let lastSample, time < lastSample { reset(); lastShake = nil }
        if let lastSample, time - lastSample > 0.18 { reset() }
        lastSample = time
        if let lastShake, time - lastShake < 0.8 { return false }
        if let gestureStart, time - gestureStart > 0.65 { clearGesture() }
        guard abs(deltaX) >= 0.5 || abs(deltaY) >= 0.5 else { return false }
        if gestureStart == nil { gestureStart = time }
        verticalTravel += abs(deltaY)
        if direction == 0 { direction = deltaX < 0 ? -1 : 1 }

        let forward = deltaX * direction
        if forward >= 0 {
            let recovered = min(forward, reverseTravel)
            travel += forward - recovered
            reverseTravel -= recovered
        } else {
            reverseTravel -= forward
            if reverseTravel >= 7 {
                if isSweep { reversals += 1 }
                else { reversals = 0; gestureStart = time }
                direction = -direction
                travel = reverseTravel
                reverseTravel = 0
                verticalTravel = abs(deltaY)
            }
        }

        guard reversals >= 2, isSweep else { return false }
        lastShake = time
        clearGesture()
        return true
    }

    public mutating func reset() {
        lastSample = nil
        clearGesture()
    }

    private var isSweep: Bool { travel >= sensitivity.minimumSweep && travel >= verticalTravel * 1.4 }

    private mutating func clearGesture() {
        gestureStart = nil
        direction = 0
        travel = 0
        verticalTravel = 0
        reversals = 0
        reverseTravel = 0
    }
}
