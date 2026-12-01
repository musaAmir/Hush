public enum FocusEffect: String, CaseIterable {
    case dim, blur

    public var title: String {
        switch self { case .dim: "Dim"; case .blur: "Blur" }
    }

    public var summary: String {
        switch self { case .dim: "Darkens background windows"; case .blur: "Softens background text and edges" }
    }

    public var alternate: Self { self == .dim ? .blur : .dim }

    public func respectingReduceTransparency(_ reduceTransparency: Bool) -> Self {
        reduceTransparency ? .dim : self
    }
}

public enum FocusTint: String, CaseIterable {
    case neutral, forest, indigo, amber

    public var title: String { rawValue.capitalized }
}

public enum DisplayScope: String, CaseIterable {
    case allDisplays, activeDisplay

    public var title: String {
        switch self { case .allDisplays: "All Displays"; case .activeDisplay: "Active Display" }
    }
}

public enum ShakeModifier: String, CaseIterable {
    case none, control, option, command

    public var title: String {
        switch self {
        case .none: "No Modifier"
        case .control: "Control ⌃"
        case .option: "Option ⌥"
        case .command: "Command ⌘"
        }
    }
}

public enum ShakeSensitivity: String, CaseIterable {
    case low, medium, high

    public var title: String { rawValue.capitalized }

    var minimumSweep: Double {
        switch self { case .low: 70; case .medium: 50; case .high: 34 }
    }
}
