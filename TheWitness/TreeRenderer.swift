import Foundation
import CoreGraphics

/// Draws one tree. A dead tree wakes from right to left: branches inside its bloom are
/// red-brown and in leaf, the rest stay bare and grey.
struct TreeRenderer {
    private static let leaves = [Paint(0xFF5A6E), Paint(0xFF8A3C), Paint(0xFFC93C), Paint(0xFF86B4)]
    private static let bare = Paint(0x43324F), alive = Paint(0xA8360F)
    private static let size = 1.25

    /// Stable per-tree randomness, so nothing flickers between frames.
    private static func hash01(_ x: Double) -> Double {
        let s = sin(x * 12.9898) * 43758.5453
        return s - floor(s)
    }

    private struct Brush {
        let ctx: CGContext, tree: Tree, reach: Double, m: Double
        var petals = [CGMutablePath(), CGMutablePath(), CGMutablePath(), CGMutablePath()]
        var tips: [CGPoint] = []

        /// 1 where the tree is in leaf, 0 where it is bare, soft in between.
        func awake(at px: Double) -> Double {
            let u = 0.5 - px / (reach * 2)          // 0 on the right, 1 on the left
            return min(1, max(0, (tree.bloomShown * 1.3 - u) * 6))
        }
    }

    /// A tree is some 300 leaves, too many to draw every frame in a full forest. It's painted
    /// once, and again only when it has grown or woken a little. The wind leans the picture.
    private struct Portrait { let grown: Int, bloom: Int, image: CGImage, box: CGRect, tips: [CGPoint] }
    private static var portraits: [UUID: Portrait] = [:]

    /// Forget the trees that have gone off screen.
    static func keepOnly(_ seen: Set<UUID>) {
        if portraits.count > seen.count { portraits = portraits.filter { seen.contains($0.key) } }
    }

    static func drawTree(_ tree: Tree, screenX: Double, windTime: Double, ready: Bool, time: Double, sway: Double, in ctx: CGContext) {
        guard tree.maturity >= 0.02, let p = portrait(of: tree) else { return }
        // Zero at the root, most at the crown.
        let lean = sin(windTime + tree.worldX * 0.01) * (0.006 + 0.02 * tree.bloomShown) * sway
        ctx.saveGState()
        ctx.concatenate(CGAffineTransform(a: 1, b: 0, c: lean, d: 1, tx: screenX, ty: tree.baseY))
        ctx.saveGState()
        ctx.scaleBy(x: 1, y: -1)      // pictures are drawn from the bottom up
        ctx.draw(p.image, in: CGRect(x: p.box.minX, y: -p.box.maxY, width: p.box.width, height: p.box.height))
        ctx.restoreGState()
        // Seeds to be had: fruit on a grown tree, or a dead tree ready to be woken.
        if tree.hasFruit || ready, !p.tips.isEmpty {
            for k in 0..<2 {
                let pick = p.tips[Int(hash01(tree.worldX + 40 + Double(k)) * Double(p.tips.count))]
                drawSeed(at: CGPoint(x: pick.x, y: pick.y + 7), radius: 5 + sin(time * 2.4 + Double(k)) * 0.7 * sway, in: ctx)
            }
        }
        ctx.restoreGState()
    }

    private static func portrait(of tree: Tree) -> Portrait? {
        let grown = Int(min(1, tree.maturity) * 60), bloom = Int((tree.bloomShown * 40).rounded())
        if let p = portraits[tree.id], p.grown == grown, p.bloom == bloom { return p }
        var t = tree
        t.maturity = max(0.02, Double(grown) / 60)
        t.bloom = Double(bloom) / 40
        let h = t.dna.height * t.maturity * size, scale = 2.0
        let box = CGRect(x: -h * 1.6 - 20, y: -h * 2.3 - 20, width: h * 3.2 + 40, height: h * 2.3 + 30).integral
        guard let c = CGContext(data: nil, width: Int(box.width * scale), height: Int(box.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.scaleBy(x: scale, y: -scale)
        c.translateBy(x: -box.minX, y: -box.maxY)
        let tips = paint(t, in: c)
        guard let image = c.makeImage() else { return nil }
        let p = Portrait(grown: grown, bloom: bloom, image: image, box: box, tips: tips)
        portraits[tree.id] = p
        return p
    }

    /// Paints a tree rooted at the origin and says where its branches end.
    private static func paint(_ tree: Tree, in ctx: CGContext) -> [CGPoint] {
        let m = tree.maturity, h = tree.dna.height * m * size
        var brush = Brush(ctx: ctx, tree: tree, reach: h * 0.95, m: m)
        ctx.setLineCap(.round)
        let thick = (tree.dna.trunkWidth + 1.5) * 2.4 * m + 1, top = -h * 0.8
        // Trunk: wide at the foot, narrow at the fork.
        ctx.setFillColor(bare.mix(alive, brush.awake(at: 0)).cg())
        ctx.beginPath()
        ctx.move(to: CGPoint(x: -thick * 0.95, y: 5))
        ctx.addQuadCurve(to: CGPoint(x: -thick * 0.36, y: top), control: CGPoint(x: -thick * 0.4, y: -h * 0.25))
        ctx.addLine(to: CGPoint(x: thick * 0.36, y: top))
        ctx.addQuadCurve(to: CGPoint(x: thick * 0.95, y: 5), control: CGPoint(x: thick * 0.4, y: -h * 0.25))
        ctx.fillPath()

        for (i, arm) in [(-0.45, 0.46), (0.45, 0.46), (0.03, 0.4)].enumerated() {
            branch(&brush, from: CGPoint(x: 0, y: top), angle: -.pi / 2 + arm.0, length: h * arm.1, depth: tree.dna.depth,
                   width: thick * 0.62, seed: hash01(tree.worldX + Double(i) + 1))
        }
        for (i, path) in brush.petals.enumerated() where !path.isEmpty {
            ctx.addPath(path)
            ctx.setFillColor(leaves[i].cg())
            ctx.fillPath()
        }
        return brush.tips
    }

    static func drawSeed(at p: CGPoint, radius r: Double, in ctx: CGContext) {
        let glow = Paint(0xFFE27A)
        if let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [glow.cg(0.75), glow.cg(0)] as CFArray, locations: [0, 1]) {
            ctx.drawRadialGradient(g, startCenter: p, startRadius: r * 0.5, endCenter: p, endRadius: r * 2.6, options: [])
        }
        ctx.setFillColor(Paint(0xFFF0A8).cg())
        ctx.fillEllipse(in: CGRect(x: p.x - r * 0.85, y: p.y - r * 1.1, width: r * 1.7, height: r * 2.2))
    }

    private static func branch(_ b: inout Brush, from p: CGPoint, angle: Double, length: Double, depth: Int, width: Double, seed: Double) {
        guard depth > 0, length >= 1.5 else { return }
        let dna = b.tree.dna
        let a = angle + dna.lean
        let e = CGPoint(x: p.x + cos(a) * length, y: p.y + sin(a) * length)
        let awake = b.awake(at: e.x)

        // A bare tree has lost some of its twigs. They return as it wakes.
        if b.tree.isDead, depth <= 2, awake < 0.5, hash01(seed + Double(depth) * 7) < 0.3 { return }

        b.ctx.setStrokeColor(bare.mix(alive, awake).cg())
        b.ctx.setLineWidth(max(1.1, width))
        b.ctx.beginPath()
        b.ctx.move(to: p)
        b.ctx.addLine(to: e)
        b.ctx.strokePath()

        let spread = dna.branchAngle * (0.85 + hash01(seed) * 0.5)
        branch(&b, from: e, angle: angle - spread, length: length * dna.branchRatio * 1.08, depth: depth - 1, width: width * 0.66, seed: hash01(seed + 17))
        branch(&b, from: e, angle: angle + spread, length: length * dna.branchRatio * 1.1, depth: depth - 1, width: width * 0.66, seed: hash01(seed + 31))

        if depth == 1 { b.tips.append(e) }
        let grown = min(1, max(0, (b.m - 0.12) / 0.4)) * awake
        if depth <= 3, grown > 0.05 {
            for k in 0..<4 {
                let s = seed * 97 + Double(k) * 3.1
                let r = (3.2 + hash01(s) * 3.4) * grown
                let at = CGPoint(x: e.x + (hash01(s + 1) - 0.5) * 21 * grown, y: e.y + (hash01(s + 2) - 0.45) * 19 * grown)
                let turn = CGAffineTransform(translationX: at.x, y: at.y).rotated(by: hash01(s + 3) * 3)
                b.petals[Int(hash01(s + 4) * 4)].addEllipse(in: CGRect(x: -r, y: -r * 0.68, width: r * 2, height: r * 1.36), transform: turn)
            }
        }
    }
}
