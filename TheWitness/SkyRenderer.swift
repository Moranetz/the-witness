import Foundation
import CoreGraphics

/// An sRGB colour that can be mixed. Everything in the world is painted with these.
struct Paint {
    var r, g, b: Double
    init(_ hex: Int) { r = Double(hex >> 16 & 255) / 255; g = Double(hex >> 8 & 255) / 255; b = Double(hex & 255) / 255 }
    func mix(_ o: Paint, _ t: Double) -> Paint {
        let k = min(1, max(0, t)); var p = self
        p.r += (o.r - r) * k; p.g += (o.g - g) * k; p.b += (o.b - b) * k
        return p
    }
    func cg(_ alpha: Double = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: alpha) }
}

/// The colours of the day. Night is violet, never black.
struct SkyRenderer {
    private static let day: [(phase: Double, top: Paint, bottom: Paint, light: Double)] = [
        (0.00, Paint(0x3F0F9C), Paint(0x9A2BD0), 0.05),
        (0.14, Paint(0x4B14AC), Paint(0xC23AC0), 0.12),
        (0.24, Paint(0x6420C8), Paint(0xFF6FA0), 0.55),
        (0.50, Paint(0x7A35E6), Paint(0xFFB08A), 0.95),
        (0.72, Paint(0x6A26D0), Paint(0xFF8458), 0.80),
        (0.84, Paint(0x5418B4), Paint(0xF2487E), 0.35),
        (1.00, Paint(0x3F0F9C), Paint(0x9A2BD0), 0.05),
    ]

    static func colors(phase: Double) -> (top: Paint, bottom: Paint, light: Double) {
        let p = phase - floor(phase)
        let i = max(1, day.firstIndex { $0.phase >= p } ?? 1)
        let a = day[i - 1], b = day[i], t = (p - a.phase) / (b.phase - a.phase)
        return (a.top.mix(b.top, t), a.bottom.mix(b.bottom, t), a.light + (b.light - a.light) * t)
    }

    /// Sun position for a given phase, screen dimensions
    static func sunPosition(phase: Double, width: Double, height: Double) -> CGPoint {
        let angle = phase * .pi * 2 - .pi / 2
        return CGPoint(x: width / 2 + cos(angle) * width * 0.34, y: height * 0.5 - sin(angle) * height * 0.34)
    }
}
