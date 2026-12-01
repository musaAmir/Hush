import AppKit
import HushCore

struct BackdropAppearance: Equatable {
    var effect: FocusEffect = .dim
    var tint: FocusTint = .neutral
    var intensity = 0.45
    var blurAmount = 0.62
    var grainAmount = 0.0

    var opacity: Float { effect == .blur ? 1 : Float(FocusGeometry.opacity(intensity)) }
    var shadeOpacity: CGFloat { effect == .blur ? FocusGeometry.opacity(intensity) : 1 }
    var grainOpacity: Float { Float(grainAmount * 0.25) }
}

extension FocusTint {
    var color: NSColor {
        switch self {
        case .neutral: .black
        case .forest: NSColor(srgbRed: 0.08, green: 0.26, blue: 0.20, alpha: 1)
        case .indigo: NSColor(srgbRed: 0.17, green: 0.19, blue: 0.39, alpha: 1)
        case .amber: NSColor(srgbRed: 0.36, green: 0.22, blue: 0.09, alpha: 1)
        }
    }
}

/// The foreground is preserved by window ordering. macOS composites the backdrop below it.
final class BackdropView: NSView {
    private let blendingMode: NSVisualEffectView.BlendingMode
    private let shade: NSView
    private var blur: NSVisualEffectView?
    private var grain: GrainView?
    private var settings = BackdropAppearance()
    private var blurTuning = BackdropBlurTuning()

    init(frame: CGRect, blendingMode: NSVisualEffectView.BlendingMode = .behindWindow, cornerRadius: CGFloat = 0) {
        self.blendingMode = blendingMode
        shade = NSView(frame: CGRect(origin: .zero, size: frame.size))
        super.init(frame: frame)
        autoresizingMask = [.width, .height]
        wantsLayer = true
        layer?.cornerRadius = cornerRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = cornerRadius > 0
        layer?.opacity = 0
        shade.wantsLayer = true
        shade.autoresizingMask = [.width, .height]
        addSubview(shade)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        updateBlurStrength()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { updateBlurStrength() }
    }

    func fadeBlur(in rect: CGRect, duration: Double, curve: FadeCurve) {
        guard let layer, bounds.intersects(rect) else { return }
        let region = rect.integral
        let outline = CGMutablePath()
        outline.addRect(bounds)
        outline.addRoundedRect(in: region, cornerWidth: 10, cornerHeight: 10)
        let mask = CAShapeLayer()
        mask.frame = layer.bounds
        mask.fillColor = NSColor.white.cgColor
        mask.fillRule = .evenOdd
        mask.path = outline

        let fill = CALayer()
        // Overlap the cutout boundary so the completed mask is fully opaque at its edges.
        fill.frame = region.insetBy(dx: -1, dy: -1)
        fill.backgroundColor = NSColor.white.cgColor
        mask.addSublayer(fill)

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = duration
        fade.timingFunction = CAMediaTimingFunction(name: curve == .smooth ? .easeInEaseOut : .linear)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak self, weak mask] in
            DispatchQueue.main.async {
                guard let self, let mask, self.layer?.mask === mask else { return }
                self.finishBlurFade()
            }
        }
        layer.mask = mask
        fill.add(fade, forKey: "hush.focusBlur")
        CATransaction.commit()
    }

    func finishBlurFade() {
        guard let layer, layer.mask != nil else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.mask = nil
        CATransaction.commit()
    }

    func apply(_ settings: BackdropAppearance) {
        if self.settings.effect != settings.effect { finishBlurFade() }
        self.settings = settings
        let showsBlur = settings.effect == .blur && settings.blurAmount > 0
        if showsBlur, blur == nil {
            let material = NSVisualEffectView(frame: bounds)
            material.autoresizingMask = [.width, .height]
            material.blendingMode = blendingMode
            material.material = .popover
            material.state = .active
            material.appearance = NSAppearance(named: .darkAqua)
            blur = material
            addSubview(material, positioned: .below, relativeTo: shade)
            // AppKit sometimes attaches the material layers on the next layout pass.
            DispatchQueue.main.async { [weak self] in self?.updateBlurStrength() }
        } else if !showsBlur {
            blur?.removeFromSuperview()
            blur = nil
            blurTuning = BackdropBlurTuning()
        }

        if settings.grainAmount > 0, grain == nil {
            let texture = GrainView(frame: bounds)
            texture.autoresizingMask = [.width, .height]
            texture.wantsLayer = true
            addSubview(texture)
            grain = texture
        } else if settings.grainAmount == 0 {
            grain?.removeFromSuperview()
            grain = nil
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shade.layer?.backgroundColor = settings.tint.color.withAlphaComponent(settings.shadeOpacity).cgColor
        grain?.layer?.opacity = settings.grainOpacity
        updateBlurStrength()
        CATransaction.commit()
    }

    private func updateBlurStrength() {
        guard let blur, let layer = blur.layer else { return }
        let amount = settings.blurAmount
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if blendingMode == .behindWindow, blurTuning.apply(radius: 2 + 116 * amount, in: layer) {
            // Very small amounts fade in gently because the system downsamples the blur.
            layer.opacity = Float(min(amount / 0.12, 1))
        } else {
            // Native material remains available if macOS changes its internal layer tree.
            layer.opacity = Float(1 - pow(1 - amount, 4))
        }
        CATransaction.commit()
    }
}

/// Tunes AppKit's existing compositor filter when the system exposes a compatible material tree.
private final class BackdropBlurTuning {
    private weak var backdrop: CALayer?
    private weak var gaussian: NSObject?
    private var appliedRadius: Double?

    func apply(radius: Double, in material: CALayer) -> Bool {
        if let backdrop, let gaussian,
           backdrop.filters?.contains(where: { ($0 as? NSObject) === gaussian }) == true,
           appliedRadius == radius { return true }
        guard let (layer, gaussian) = findGaussian(in: material), let parent = layer.superlayer,
              var filters = layer.filters,
              let index = filters.firstIndex(where: { ($0 as? NSObject) === gaussian }),
              let gaussianCopy = (gaussian as? NSCopying)?.copy(with: nil) as? NSObject else { return false }

        // Replacing the filter object makes Core Animation commit the parameter to the compositor.
        gaussianCopy.setValue(radius, forKey: "inputRadius")
        filters[index] = gaussianCopy
        if let saturation = filter(named: "colorSaturate", input: "inputAmount", in: filters),
           let saturationIndex = filters.firstIndex(where: { ($0 as? NSObject) === saturation }),
           let saturationCopy = (saturation as? NSCopying)?.copy(with: nil) as? NSObject {
            saturationCopy.setValue(0.86, forKey: "inputAmount")
            filters[saturationIndex] = saturationCopy
        }
        layer.filters = filters
        // The material's color coats would flatten the background on top of the blur.
        for coat in parent.sublayers ?? [] where coat !== layer && coat.backgroundColor != nil {
            coat.isHidden = true
        }
        backdrop = layer
        self.gaussian = gaussianCopy
        appliedRadius = radius
        return true
    }

    private func findGaussian(in layer: CALayer) -> (CALayer, NSObject)? {
        if let filters = layer.filters, let gaussian = filter(named: "gaussianBlur", input: "inputRadius", in: filters) {
            return (layer, gaussian)
        }
        for child in layer.sublayers ?? [] {
            if let result = findGaussian(in: child) { return result }
        }
        return nil
    }

    private func filter(named name: String, input: String, in filters: [Any]) -> NSObject? {
        for case let filter as NSObject in filters {
            guard filter.responds(to: NSSelectorFromString("type")),
                  filter.responds(to: NSSelectorFromString("inputKeys")),
                  filter.value(forKey: "type") as? String == name,
                  (filter.value(forKey: "inputKeys") as? [String])?.contains(input) == true else { continue }
            return filter
        }
        return nil
    }
}
