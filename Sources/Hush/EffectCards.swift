import HushCore
import SwiftUI

final class EffectCardsModel: ObservableObject {
    @Published var appearance = BackdropAppearance()
    var select: (FocusEffect) -> Void = { _ in }
}

struct EffectCards: View {
    @ObservedObject var model: EffectCardsModel

    var body: some View {
        HStack(spacing: 12) {
            ForEach(FocusEffect.allCases, id: \.self) { effect in
                card(for: effect)
            }
        }
        .padding(3)
    }

    private func card(for effect: FocusEffect) -> some View {
        let selected = model.appearance.effect == effect
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        return Button { model.select(effect) } label: {
            VStack(alignment: .leading, spacing: 9) {
                EffectSample(effect: effect, style: model.appearance)
                    .frame(height: 97)
                    .accessibilityHidden(true)
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(effect.title).font(.system(size: 14, weight: .semibold))
                        Text(effect.summary).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 6)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 17))
                        .foregroundStyle(selected ? Color.accentColor : Color.secondary.opacity(0.55))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 3)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape.fill(selected ? Color.accentColor.opacity(0.10) : Color.primary.opacity(0.035))
                shape.strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.13), lineWidth: selected ? 1.5 : 1)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(effect.title)
        .accessibilityHint(effect.summary)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct EffectSample: View {
    let effect: FocusEffect
    let style: BackdropAppearance

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .topLeading) {
                background(size)
                    .blur(radius: effect == .blur ? style.blurAmount * 10 : 0)
                Color(nsColor: style.tint.color).opacity(style.intensity)
                if style.grainAmount > 0 {
                    Image(nsImage: GrainTexture.tile)
                        .resizable(resizingMode: .tile)
                        .opacity(Double(style.grainOpacity) * (effect == .dim ? style.intensity : 1))
                }
                focusedWindow
                    .frame(width: size.width * 0.56, height: 65)
                    .offset(x: size.width * 0.36, y: 25)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipShape(.rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.10), lineWidth: 1) }
        }
    }

    private func background(_ size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.20, green: 0.26, blue: 0.37), Color(red: 0.10, green: 0.13, blue: 0.22)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            backgroundWindow(color: Color(red: 0.45, green: 0.57, blue: 0.82), symbol: "photo")
                .frame(width: size.width * 0.50, height: 69)
                .offset(x: size.width * 0.05, y: 11)
            backgroundWindow(color: Color(red: 0.85, green: 0.55, blue: 0.40), symbol: "list.bullet")
                .frame(width: size.width * 0.41, height: 61)
                .offset(x: size.width * 0.58, y: 5)
        }
    }

    private func backgroundWindow(color: Color, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 3) {
                ForEach(0..<3) { _ in Circle().fill(.white.opacity(0.53)).frame(width: 3, height: 3) }
                Spacer(minLength: 0)
            }
            HStack(alignment: .top, spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 13))
                    .frame(width: 30, height: 27)
                    .foregroundStyle(color)
                    .background(color.opacity(0.19), in: .rect(cornerRadius: 4))
                lines(color: color)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 7).fill(color.opacity(0.28))
            RoundedRectangle(cornerRadius: 7).strokeBorder(color.opacity(0.71), lineWidth: 1)
        }
    }

    private var focusedWindow: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                ForEach(0..<3) { _ in Circle().fill(hushAccent.opacity(0.47)).frame(width: 3, height: 3) }
                Spacer(minLength: 0)
                Image(systemName: "scope").font(.system(size: 8)).foregroundStyle(hushAccent)
            }
            Text("Active window").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
            lines(color: hushAccent.opacity(0.55))
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 8).fill(Color(red: 0.12, green: 0.22, blue: 0.16))
            RoundedRectangle(cornerRadius: 8).strokeBorder(hushAccent.opacity(0.60), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.37), radius: 5, y: 3)
    }

    private func lines(color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Capsule().fill(color.opacity(0.75)).frame(width: 34, height: 2)
            Capsule().fill(color.opacity(0.48)).frame(width: 23, height: 2)
        }
    }
}
