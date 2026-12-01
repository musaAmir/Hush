import HushCore
import SwiftUI

let hushAccent = Color(red: 0.77, green: 0.89, blue: 0.66)

struct HushMark: View {
    var size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.29, style: .continuous)
        Image(systemName: "circle.lefthalf.filled")
            .font(.system(size: size * 0.48, weight: .medium))
            .foregroundStyle(hushAccent)
            .frame(width: size, height: size)
            .background {
                shape.fill(.linearGradient(colors: [Color(red: 0.25, green: 0.32, blue: 0.21), Color(red: 0.12, green: 0.17, blue: 0.13)], startPoint: .topLeading, endPoint: .bottomTrailing))
                shape.strokeBorder(hushAccent.opacity(0.28), lineWidth: 1)
            }
            .accessibilityHidden(true)
    }
}

struct HushGlassGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: 8) { content }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

struct HushGlassButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        HushGlassButton(label: configuration.label, prominent: prominent, pressed: configuration.isPressed)
    }
}

private struct HushGlassButton<Label: View>: View {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var hovering = false

    let label: Label
    let prominent: Bool
    let pressed: Bool

    var body: some View {
        surface
            .opacity(enabled ? 1 : 0.45)
            .onHover { hovering = $0 }
    }

    private var styledLabel: some View {
        label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(prominent ? Color(red: 0.08, green: 0.13, blue: 0.08) : .white)
            .contentShape(.capsule)
    }

    @ViewBuilder private var surface: some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *), !reduceTransparency {
            styledLabel.glassEffect(
                .regular.tint(prominent ? hushAccent : .white.opacity(hovering ? 0.16 : 0.06)).interactive(),
                in: .capsule
            )
        } else {
            fallback
        }
        #else
        fallback
        #endif
    }

    private var fallback: some View {
        styledLabel.background {
            if prominent {
                Capsule().fill(hushAccent.opacity(pressed ? 0.8 : 1))
            } else {
                Capsule().fill(.regularMaterial)
                Capsule().fill(.white.opacity(pressed ? 0.18 : hovering ? 0.12 : 0.06))
                Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1)
            }
        }
    }
}

/// A schematic of the foreground window and shaded windows, scaled for the panel or the welcome tour.
struct FocusIllustration: View {
    let intensity: Double
    var detailed = false
    var effect: FocusEffect = .dim
    var tint: FocusTint = .neutral
    var blurAmount = 0.62

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            ZStack(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    window(active: false)
                        .frame(width: width * 0.64, height: height * 0.66)
                        .offset(x: width * 0.03, y: height * 0.09)
                    window(active: false)
                        .frame(width: width * 0.57, height: height * 0.59)
                        .offset(x: width * 0.40, y: height * 0.38)
                }
                .blur(radius: effect == .blur ? blurAmount * 5 : 0)
                RoundedRectangle(cornerRadius: detailed ? 16 : 7)
                    .fill(Color(nsColor: tint.color).opacity(intensity))
                window(active: true)
                    .frame(width: width * 0.68, height: height * 0.66)
                    .offset(x: width * 0.19, y: height * 0.21)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func window(active: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: detailed ? 13 : 6, style: .continuous)
        let fill = active ? Color(red: 0.18, green: 0.25, blue: 0.18) : Color(red: 0.26, green: 0.32, blue: 0.27)
        return VStack(alignment: .leading, spacing: detailed ? 10 : 4) {
            HStack(spacing: detailed ? 4 : 2) {
                ForEach(0..<3) { _ in
                    Circle().fill(.white.opacity(0.33)).frame(width: detailed ? 5 : 2.5, height: detailed ? 5 : 2.5)
                }
                Spacer(minLength: 0)
                if detailed && active {
                    Image(systemName: "scope")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(hushAccent)
                }
            }
            Rectangle().fill(.white.opacity(0.12)).frame(height: 1)
            if detailed && active {
                Text("Focused window")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            Capsule().fill(.white.opacity(0.20)).frame(maxWidth: detailed ? 82 : 23).frame(height: detailed ? 3 : 2)
            Capsule().fill(.white.opacity(0.13)).frame(maxWidth: detailed ? 58 : 15).frame(height: detailed ? 3 : 2)
            Spacer(minLength: 0)
        }
        .padding(detailed ? 12 : 5)
        .background {
            shape.fill(.linearGradient(colors: [fill, fill.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.strokeBorder(active ? hushAccent.opacity(0.50) : .white.opacity(0.28), lineWidth: 1)
        }
        .clipped()
        .shadow(color: .black.opacity(active ? 0.35 : 0.1), radius: detailed ? 14 : 3, x: 0, y: detailed ? 8 : 2)
    }
}
