import Foundation
import CoreGraphics

public enum FocusGeometry {
    public static func displayIndex(for window: CGRect, in displays: [CGRect]) -> Int? {
        var bestIndex: Int?
        var bestArea: CGFloat = 0
        for (index, display) in displays.enumerated() {
            let overlap = window.intersection(display)
            guard !overlap.isNull else { continue }
            let area = overlap.width * overlap.height
            if area > bestArea {
                bestArea = area
                bestIndex = index
            }
        }
        return bestIndex
    }

    static func unitAmount(_ value: Double, fallback: Double) -> Double {
        value.isFinite ? min(1, max(0, value)) : fallback
    }

    public static func opacity(_ value: Double) -> Double {
        value.isFinite ? min(0.85, max(0.05, value)) : 0.45
    }
}
