import HushCore
import SwiftUI

struct PauseDuration: Identifiable {
    static let choices = [Self(minutes: 5, title: "5 minutes"), Self(minutes: 15, title: "15 minutes"), Self(minutes: 60, title: "1 hour")]

    let minutes: Int
    let title: String
    var id: Int { minutes }
}

struct HushStatus: Equatable {
    enum Mode: Equatable {
        case needsAccess, active, off, paused(Date), peeking
    }

    let enabled: Bool
    let pausedUntil: Date?
    let trusted: Bool
    let intensity: Double
    let blurAmount: Double
    let effect: FocusEffect
    let renderedEffect: FocusEffect
    let tint: FocusTint
    let peeking: Bool
    let shortcut: String?
    let targetAppIsExcluded: Bool

    var mode: Mode {
        guard trusted else { return .needsAccess }
        if let pausedUntil { return .paused(pausedUntil) }
        if peeking { return .peeking }
        return enabled ? .active : .off
    }

    var title: String {
        switch mode {
        case .needsAccess: "Accessibility needed"
        case .active: renderedEffect == .blur ? "Blur on" : "Dimming on"
        case .off: "Hush is off"
        case .paused: "Hush is paused"
        case .peeking: "Peeking"
        }
    }

    var explanation: String {
        switch mode {
        case .needsAccess: "Allow Hush to follow the active window."
        case .active: "Your active window stays clear."
        case .off: "All windows stay clear."
        case .peeking: "Release Shift to restore the effect."
        case .paused(let date): "Resumes at \(date.formatted(date: .omitted, time: .shortened))."
        }
    }
}

final class ControlPanelModel: ObservableObject {
    @Published var status: HushStatus
    let targetApp: ExcludedApplication?
    var onToggle: () -> Void = {}
    var onPause: (Int?) -> Void = { _ in }
    var onEffectChange: (FocusEffect) -> Void = { _ in }
    var onIntensityChange: (Double) -> Void = { _ in }
    var onSetup: () -> Void = {}
    var onToggleAppException: () -> Void = {}
    var onSettings: () -> Void = {}
    var onCheckForUpdates: () -> Void = {}
    var onClose: () -> Void = {}
    var onQuit: () -> Void = {}

    init(status: HushStatus, targetApp: ExcludedApplication?) {
        self.status = status
        self.targetApp = targetApp
    }
}

struct ControlPanel: View {
    @ObservedObject var model: ControlPanelModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showingPauseOptions = false

    private var status: HushStatus { model.status }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            statusCard
            if status.mode == .needsAccess {
                Button(action: model.onSetup) {
                    Label("Set Up Accessibility", systemImage: "hand.raised")
                        .frame(maxWidth: .infinity, minHeight: 34)
                }
                .buttonStyle(HushGlassButtonStyle(prominent: true))
            }
            intensityCard
            if status.mode != .needsAccess { pauseControls }
            footer
        }
        .padding(16)
        .frame(width: 340)
        .foregroundStyle(.white)
        .tint(hushAccent)
        .background {
            Rectangle().fill(.regularMaterial)
            Rectangle().fill(Color(red: 0.045, green: 0.071, blue: 0.060).opacity(0.83))
        }
        .preferredColorScheme(.dark)
        .onChange(of: status.mode) { _, _ in showingPauseOptions = false }
        .onExitCommand {
            if showingPauseOptions { setPauseOptions(false) }
            else { model.onClose() }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            HushMark(size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("Hush").font(.system(size: 18, weight: .semibold))
                Text("Window focus").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: model.onSettings) {
                Image(systemName: "gearshape")
                    .frame(width: 34, height: 32)
            }
            .buttonStyle(HushGlassButtonStyle())
            .keyboardShortcut(",", modifiers: .command)
            .accessibilityLabel("Settings")
            .help("Hush Settings (⌘,)")
        }
    }

    private var statusCard: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: statusSymbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(statusColor)
                        .accessibilityHidden(true)
                    Text(status.title).font(.system(size: 15, weight: .semibold))
                }
                Text(status.explanation)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.73))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if status.mode == .active || status.mode == .off {
                FocusIllustration(intensity: status.mode == .active ? status.intensity : 0,
                                  effect: status.renderedEffect, tint: status.tint,
                                  blurAmount: status.mode == .active ? status.blurAmount : 0)
                    .frame(width: 58, height: 43)
            }
            if status.mode != .needsAccess {
                Toggle("Hush", isOn: Binding(get: { status.enabled && status.pausedUntil == nil }, set: { _ in model.onToggle() }))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.small)
                    .accessibilityHint("Turns the background effect on or off")
            }
        }
        .padding(13)
        .frame(minHeight: 74)
        .background {
            let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
            shape.fill(.linearGradient(colors: [Color(red: 0.17, green: 0.24, blue: 0.18), Color(red: 0.10, green: 0.15, blue: 0.13)], startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.strokeBorder(statusColor.opacity(0.18), lineWidth: 1)
        }
    }

    private var statusSymbol: String {
        switch status.mode {
        case .needsAccess: "lock.shield"
        case .active: "circle.fill"
        case .off: "circle"
        case .paused: "pause.circle.fill"
        case .peeking: "eye"
        }
    }

    private var statusColor: Color {
        switch status.mode {
        case .active: hushAccent
        case .off: .white.opacity(0.65)
        case .paused, .peeking, .needsAccess: Color(red: 0.97, green: 0.79, blue: 0.52)
        }
    }

    private var intensityCard: some View {
        VStack(spacing: 8) {
            HStack {
                Text("Background effect").font(.system(size: 12, weight: .medium))
                Spacer()
                Picker("Background effect", selection: Binding(get: { status.effect }, set: model.onEffectChange)) {
                    ForEach(FocusEffect.allCases, id: \.self) { effect in
                        Text(effect.title).tag(effect)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 105)
            }
            Divider()
            HStack {
                Text("Darkness").font(.system(size: 12, weight: .medium))
                Spacer()
                Text(status.intensity, format: .percent.precision(.fractionLength(0)))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(hushAccent)
                    .accessibilityHidden(true)
            }
            HStack(spacing: 7) {
                Image(systemName: "sun.min").accessibilityHidden(true)
                Slider(value: Binding(get: { status.intensity }, set: model.onIntensityChange), in: 0.05...0.85) {
                    Text("Darkness")
                }
                .labelsHidden()
                .accessibilityValue(status.intensity.formatted(.percent.precision(.fractionLength(0))))
                Image(systemName: "moon.fill").accessibilityHidden(true)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.white.opacity(0.06), in: .rect(cornerRadius: 14))
    }

    private var pauseControls: some View {
        VStack(spacing: 8) {
            if status.pausedUntil != nil {
                Button { model.onPause(nil) } label: {
                    Label("Resume Hush", systemImage: "play.fill")
                        .frame(maxWidth: .infinity, minHeight: 33)
                }
                .buttonStyle(HushGlassButtonStyle(prominent: true))
            } else {
                Button { setPauseOptions(!showingPauseOptions) } label: {
                    HStack(spacing: 8) {
                        Label("Pause Hush", systemImage: "pause")
                        Spacer()
                        Image(systemName: showingPauseOptions ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 33)
                }
                .buttonStyle(HushGlassButtonStyle())
                .disabled(!status.enabled)
                .accessibilityValue(showingPauseOptions ? "Expanded" : "Collapsed")
                if showingPauseOptions {
                    HushGlassGroup {
                        HStack(spacing: 8) {
                            ForEach(PauseDuration.choices) { duration in
                                Button { model.onPause(duration.minutes) } label: {
                                    Text(duration.title).frame(maxWidth: .infinity, minHeight: 29)
                                }
                                .buttonStyle(HushGlassButtonStyle())
                            }
                        }
                        .controlSize(.regular)
                    }
                }
            }
        }
    }

    private var footer: some View {
        HStack {
            if let shortcut = status.shortcut {
                HStack(spacing: 5) {
                    Image(systemName: "keyboard")
                    Text("Toggle")
                    Text(shortcut).monospaced()
                }
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.72))
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Toggle Hush shortcut: \(shortcut)")
            }
            Spacer()
            Menu {
                if let app = model.targetApp {
                    Button(status.targetAppIsExcluded ? "Include \(app.name)" : "Exclude \(app.name)", action: model.onToggleAppException)
                    Divider()
                }
                Button("Check for Updates…", action: model.onCheckForUpdates)
                Divider()
                Button("Quit Hush", action: model.onQuit).keyboardShortcut("q", modifiers: .command)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 28, height: 22)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("More Hush actions")
            .help("More Hush actions")
        }
    }

    private func setPauseOptions(_ showing: Bool) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { showingPauseOptions = showing }
    }
}
