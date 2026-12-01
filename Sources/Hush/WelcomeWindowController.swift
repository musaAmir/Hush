import AppKit
import ApplicationServices
import SwiftUI

struct AccessibilityAccess {
    static var isGranted: Bool { AXIsProcessTrusted() }

    static func request() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    static func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }
}

final class WelcomeWindowController: NSWindowController, NSWindowDelegate {
    var onClose: (() -> Void)?
    private let model: WelcomeModel

    init(trusted: Bool, shortcut: String?, startAtAccess: Bool) {
        model = WelcomeModel(trusted: trusted, shortcut: shortcut, step: startAtAccess ? .access : .welcome)
        let size = NSSize(width: 740, height: 460)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Welcome to Hush"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        let hosting = NSHostingController(rootView: WelcomeView(model: model))
        hosting.safeAreaRegions = []
        hosting.sizingOptions = []
        window.contentViewController = hosting
        window.setContentSize(size)
        super.init(window: window)
        window.delegate = self
        window.center()
        model.onFinish = { [weak self] in self?.close() }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func updateAccess(_ trusted: Bool) {
        if model.trusted != trusted { model.trusted = trusted }
    }

    func showAccessStep() { model.step = .access }

    func windowWillClose(_ notification: Notification) { onClose?() }
}

private final class WelcomeModel: ObservableObject {
    enum Step: Int, CaseIterable {
        case welcome, access, ready

        var title: String {
            switch self {
            case .welcome: "Welcome to Hush."
            case .access: "Allow window access."
            case .ready: "Find Hush up top."
            }
        }
    }

    @Published var trusted: Bool
    @Published var step: Step
    let shortcut: String?
    var onFinish: () -> Void = {}

    init(trusted: Bool, shortcut: String?, step: Step) {
        self.trusted = trusted
        self.shortcut = shortcut
        self.step = step
    }
}

private struct WelcomeView: View {
    @ObservedObject var model: WelcomeModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HushMark(size: 48)
                Spacer(minLength: 18)
                introduction
                Spacer(minLength: 16)
                navigation
            }
            .padding(.leading, 32)
            .padding(.trailing, 25)
            .padding(.top, 46)
            .padding(.bottom, 32)
            .frame(width: 365, alignment: .leading)

            WelcomeArtwork(step: model.step, trusted: model.trusted)
                .padding(.trailing, 16)
                .padding(.vertical, 16)
        }
        .frame(width: 740, height: 460)
        .foregroundStyle(.white)
        .background(Color(red: 0.058, green: 0.086, blue: 0.070))
        .preferredColorScheme(.dark)
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(model.step.title)
                .font(.system(size: 30, weight: .semibold))
                .tracking(-0.85)
                .accessibilityAddTraits(.isHeader)
            switch model.step {
            case .welcome:
                paragraph("Hush dims or blurs the windows behind the one you’re using, so your work stays in focus.")
            case .access:
                paragraph("macOS requires Accessibility permission so Hush can follow the active window.")
                Label("Hush never records your screen or collects analytics.", systemImage: "lock.shield")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(hushAccent)
                    .fixedSize(horizontal: false, vertical: true)
                if model.trusted {
                    Label("Accessibility is enabled", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(hushAccent)
                }
            case .ready:
                paragraph("Click the half-circle icon in your menu bar to switch effects, take a break, or open Settings.")
                if let shortcut = model.shortcut {
                    HStack(spacing: 9) {
                        Text("Toggle Hush")
                        Text(shortcut)
                            .monospaced()
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(.white.opacity(0.10), in: .rect(cornerRadius: 6))
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(hushAccent)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .id(model.step)
    }

    private func paragraph(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 14))
            .foregroundStyle(.white.opacity(0.75))
            .lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var navigation: some View {
        VStack(alignment: .leading, spacing: 16) {
            if model.step == .access, !model.trusted {
                Button("Open Accessibility Settings ↗", action: AccessibilityAccess.openSystemSettings)
                    .buttonStyle(.link)
                    .tint(hushAccent)
                    .accessibilityLabel("Open Accessibility Settings")
            }
            HushGlassGroup {
                HStack(spacing: 10) {
                    if model.step != .welcome {
                        Button { go(to: model.step == .ready ? .access : .welcome) } label: {
                            Image(systemName: "chevron.left").frame(width: 38, height: 36)
                        }
                        .buttonStyle(HushGlassButtonStyle())
                        .accessibilityLabel("Back")
                    }
                    primaryAction
                    if model.step == .access, !model.trusted {
                        Button("Not Now") { go(to: .ready) }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.78))
                            .padding(.leading, 2)
                    }
                }
            }
            HStack(spacing: 4) {
                ForEach(WelcomeModel.Step.allCases, id: \.rawValue) { step in
                    Capsule()
                        .fill(step == model.step ? hushAccent : .white.opacity(0.20))
                        .frame(width: step == model.step ? 17 : 5, height: 5)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Step \(model.step.rawValue + 1) of \(WelcomeModel.Step.allCases.count)")
        }
    }

    private var primaryAction: some View {
        let title: String
        let action: () -> Void
        switch model.step {
        case .welcome:
            title = "Get Started"
            action = { go(to: .access) }
        case .access where !model.trusted:
            title = "Enable Accessibility"
            action = AccessibilityAccess.request
        case .access:
            title = "Continue"
            action = { go(to: .ready) }
        case .ready:
            title = "Done"
            action = model.onFinish
        }
        return Button(action: action) {
            Text(title)
                .padding(.horizontal, 15)
                .frame(minHeight: 36)
        }
        .buttonStyle(HushGlassButtonStyle(prominent: true))
        .keyboardShortcut(.defaultAction)
    }

    private func go(to step: WelcomeModel.Step) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.20)) { model.step = step }
    }
}

private struct WelcomeArtwork: View {
    let step: WelcomeModel.Step
    let trusted: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 23).fill(Color(red: 0.075, green: 0.12, blue: 0.093))
            RadialGradient(colors: [hushAccent.opacity(0.24), .clear], center: .init(x: 0.57, y: 0.34), startRadius: 16, endRadius: 240)
            Canvas { context, size in
                for x in stride(from: 10.0, to: size.width, by: 14.0) {
                    for y in stride(from: 10.0, to: size.height, by: 14.0) {
                        let dot = CGRect(x: x, y: y, width: 1.2, height: 1.2)
                        context.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.16)))
                    }
                }
            }
            illustration
                .id(step)
                .transition(.opacity)
        }
        .clipShape(.rect(cornerRadius: 23))
        .overlay { RoundedRectangle(cornerRadius: 23).strokeBorder(.white.opacity(0.10), lineWidth: 1) }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    @ViewBuilder private var illustration: some View {
        switch step {
        case .welcome:
            FocusIllustration(intensity: 0.43, detailed: true)
                .frame(width: 274, height: 200)
        case .access:
            VStack(spacing: 16) {
                Image(systemName: "lock.shield")
                    .font(.system(size: 29, weight: .light))
                    .foregroundStyle(hushAccent)
                    .frame(width: 66, height: 66)
                    .background(hushAccent.opacity(0.09), in: .rect(cornerRadius: 21))
                    .overlay { RoundedRectangle(cornerRadius: 21).strokeBorder(hushAccent.opacity(0.24), lineWidth: 1) }
                VStack(alignment: .leading, spacing: 12) {
                    Label("Accessibility", systemImage: "figure.wave.circle")
                        .font(.system(size: 13, weight: .semibold))
                    Divider()
                    HStack {
                        HushMark(size: 24)
                        Text("Hush").font(.system(size: 13, weight: .medium))
                        Spacer()
                        Image(systemName: trusted ? "checkmark.circle.fill" : "circle.dashed")
                            .foregroundStyle(hushAccent)
                    }
                }
                .padding(14)
                .frame(width: 207)
                .background(.black.opacity(0.40), in: .rect(cornerRadius: 15))
                .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(.white.opacity(0.14), lineWidth: 1) }
            }
        case .ready:
            VStack(alignment: .trailing, spacing: 9) {
                HStack(spacing: 12) {
                    Image(systemName: "wifi")
                    Image(systemName: "battery.75percent")
                    Image(systemName: "circle.lefthalf.filled")
                        .foregroundStyle(hushAccent)
                        .padding(6)
                        .background(hushAccent.opacity(0.14), in: .rect(cornerRadius: 5))
                }
                .font(.system(size: 12, weight: .medium))
                .padding(8)
                .frame(width: 238, alignment: .trailing)
                .background(.black.opacity(0.42), in: .rect(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        HushMark(size: 26)
                        Text("Hush").font(.system(size: 14, weight: .semibold))
                        Spacer()
                        Image(systemName: "gearshape").foregroundStyle(.white.opacity(0.72))
                    }
                    Divider()
                    Label("Darkness", systemImage: "sun.min")
                    Label("Pause Hush", systemImage: "pause")
                }
                .font(.system(size: 12))
                .padding(13)
                .frame(width: 178)
                .background(Color(red: 0.10, green: 0.16, blue: 0.12), in: .rect(cornerRadius: 14))
                .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(hushAccent.opacity(0.25), lineWidth: 1) }
            }
        }
    }
}
