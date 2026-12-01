import AppKit

/// A static, seamless noise tile shared by display overlays and the Settings illustrations.
enum GrainTexture {
    private static let side = 256
    static let tile = NSImage(cgImage: makeTile(), size: NSSize(width: side, height: side))

    private static func makeTile() -> CGImage {
        var seed: UInt32 = 0x7B21293D
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        for offset in stride(from: 0, to: pixels.count, by: 4) {
            seed ^= seed << 13
            seed ^= seed >> 17
            seed ^= seed << 5
            let alpha = UInt8(truncatingIfNeeded: seed >> 8)
            let component = seed & 1 == 0 ? alpha : 0
            pixels[offset] = component
            pixels[offset + 1] = component
            pixels[offset + 2] = component
            pixels[offset + 3] = alpha
        }
        let data = Data(pixels) as CFData
        return CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: CGDataProvider(data: data)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }
}

final class GrainView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        NSColor(patternImage: GrainTexture.tile).setFill()
        dirtyRect.fill()
    }
}
