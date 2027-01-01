import Foundation
import CoreGraphics

/// Draw all visual effects (plant, water, touch, ash, ground ripples)
struct EffectsRenderer {

    static func drawEffect(_ e: VisualEffect, camX: Double, camY: Double, time: Double, in ctx: CGContext) {
        let p = e.time / e.duration
        guard p <= 1 else { return }
        let x = e.x - camX, y = e.y - camY * 0.5, out = 1 - pow(1 - p, 3)

        func burst(_ colors: [Int], count: Int, spread: Double, rise: Double, size: Double) {
            for i in 0..<count {
                let a = Double(i) / Double(count) * .pi * 2 + Double(i % 3) * 0.4
                let far = spread * out * (0.6 + Double(i * 7 % 5) * 0.1), s = size * (1 - p * 0.7)
                ctx.setFillColor(Paint(colors[i % colors.count]).cg(min(1, (1 - p) * 2)))
                ctx.fillEllipse(in: CGRect(x: x + cos(a) * far - s, y: y + sin(a) * far * 0.6 - rise * out + p * p * 26 - s * 0.7, width: s * 2, height: s * 1.4))
            }
        }

        switch e.type {
        case .plant: burst([0x8BE03A, 0xFFE27A, 0x5CC92E], count: 14, spread: 52, rise: 26, size: 5)
        case .touch: burst([0xFF5A6E, 0xFFC93C, 0xFF86B4, 0xFF8A3C], count: 16, spread: 62, rise: 14, size: 5)
        case .ash: burst([0xD9CCDF, 0x7C6A86, 0xB8A8C0], count: 12, spread: 44, rise: 10, size: 4.5)
        case .ground: burst([0xE8C648, 0xA595AC, 0x8BE03A], count: 7, spread: 26, rise: 14, size: 3.5)
        case .water:
            for i in 0..<3 {
                let r = max(0, out - Double(i) * 0.22) * 70
                ctx.setStrokeColor(Paint(0xE4FBFF).cg((1 - p) * 0.9))
                ctx.setLineWidth(2.5)
                ctx.strokeEllipse(in: CGRect(x: x - r, y: y - r * 0.22, width: r * 2, height: r * 0.44))
            }
        }
    }

    /// A thread in the soil between two living trees
    static func drawMycelium(_ link: MyceliumLink, camX: Double, time: Double, in ctx: CGContext) {
        let a = CGPoint(x: link.aX - camX, y: link.aY + 6), b = CGPoint(x: link.bX - camX, y: link.bY + 6)
        let mid = CGPoint(x: (a.x + b.x) / 2, y: max(a.y, b.y) + 50 + sin(time + link.aX) * 4)
        let alpha = min(1, link.alpha / 0.4)

        ctx.setStrokeColor(Paint(0xFFF0A8).cg(alpha * 0.85))
        ctx.setLineWidth(2)
        ctx.beginPath()
        ctx.move(to: a)
        ctx.addQuadCurve(to: b, control: mid)
        ctx.strokePath()

        let t = (time * 0.35 + link.aX * 0.01).truncatingRemainder(dividingBy: 1), u = 1 - t
        ctx.setFillColor(Paint(0xFFFFFF).cg(alpha))
        ctx.fillEllipse(in: CGRect(x: u * u * a.x + 2 * u * t * mid.x + t * t * b.x - 3.5, y: u * u * a.y + 2 * u * t * mid.y + t * t * b.y - 3.5, width: 7, height: 7))
    }

    static func drawBird(_ bird: Bird, camX: Double, camY: Double, in ctx: CGContext) {
        let x = bird.x - camX, y = bird.y - camY * 0.35
        let s = bird.size * 3.2, lift = sin(bird.wingPhase) * s * 0.7
        ctx.setFillColor(Paint(0xFFF3DC).cg())
        ctx.beginPath()
        ctx.move(to: CGPoint(x: x - s, y: y - lift))
        ctx.addQuadCurve(to: CGPoint(x: x, y: y + 1), control: CGPoint(x: x - s * 0.4, y: y - lift * 0.5 - 4))
        ctx.addQuadCurve(to: CGPoint(x: x + s, y: y - lift), control: CGPoint(x: x + s * 0.4, y: y - lift * 0.5 - 4))
        ctx.addQuadCurve(to: CGPoint(x: x, y: y + 5), control: CGPoint(x: x + s * 0.35, y: y))
        ctx.addQuadCurve(to: CGPoint(x: x - s, y: y - lift), control: CGPoint(x: x - s * 0.35, y: y))
        ctx.fillPath()
    }
}
