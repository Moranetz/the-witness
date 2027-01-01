import Foundation
import CoreGraphics

/// Paints one frame of the world into a context whose origin is the top left.
struct WorldRenderer {
    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    static func draw(_ e: GameEngine, still: Bool, in ctx: CGContext, W: Double, H: Double) {
        let t = e.time, sway = still ? 0.0 : 1.0
        let phase = e.dayTime / GameConstants.dayLength
        let sky = SkyRenderer.colors(phase: phase)
        let lift = -e.camY * 0.5

        gradient([sky.top, sky.bottom], from: 0, to: H * 0.68, in: ctx)
        if sky.light < 0.3 { drawStars(strength: (0.3 - sky.light) / 0.3, time: t * sway, in: ctx, W: W, H: H) }
        drawSun(phase: phase, in: ctx, W: W, H: H)
        drawClouds(sky: sky.bottom, time: t * sway, camX: e.camX, in: ctx, W: W, H: H)
        drawHills(e, sky: sky, in: ctx, W: W, H: H)
        for bird in e.birds where abs(bird.x - e.camX - W / 2) < W / 2 + 40 {
            EffectsRenderer.drawBird(bird, camX: e.camX, camY: e.camY, in: ctx)
        }

        // Trees and threads stand on the ground, so they take its camera shift.
        ctx.saveGState()
        ctx.translateBy(x: 0, y: lift)
        let seen = e.trees.filter { abs($0.worldX - e.camX - W / 2) < W / 2 + 190 }
            .sorted { (e.isReady($0) ? 1 : 0, $0.baseY) < (e.isReady($1) ? 1 : 0, $1.baseY) }
        TreeRenderer.keepOnly(Set(seen.map(\.id)))
        for tree in seen {
            TreeRenderer.drawTree(tree, screenX: tree.worldX - e.camX, windTime: t * 0.7, ready: e.isReady(tree), time: t, sway: sway, in: ctx)
        }
        ctx.restoreGState()

        drawGround(e, light: sky.light, in: ctx, W: W, H: H)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: lift)
        for link in e.mycelium { EffectsRenderer.drawMycelium(link, camX: e.camX, time: t * sway, in: ctx) }
        ctx.restoreGState()

        drawPlayer(e, in: ctx)
        drawWater(e, sky: sky.top, time: t * sway, in: ctx, W: W, H: H)
        drawAir(e, light: sky.light, time: t, in: ctx, W: W, H: H)
        for effect in e.effects { EffectsRenderer.drawEffect(effect, camX: e.camX, camY: e.camY, time: t, in: ctx) }
    }

    private static func gradient(_ c: [Paint], from y0: Double, to y1: Double, in ctx: CGContext) {
        guard let g = CGGradient(colorsSpace: space, colors: c.map { $0.cg() } as CFArray, locations: nil) else { return }
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    // MARK: - Sky
    private static func drawStars(strength: Double, time t: Double, in ctx: CGContext, W: Double, H: Double) {
        for i in 0..<70 {
            let f = Double(i), r = Double(i % 4) * 0.35 + 0.7
            ctx.setFillColor(Paint(0xFFE9C8).cg(strength * (0.65 + sin(t * (1 + Double(i % 3) * 0.5) + f) * 0.3)))
            ctx.fillEllipse(in: CGRect(x: (f * 137.5 + f * f * 0.3).truncatingRemainder(dividingBy: W), y: (f * 89.3).truncatingRemainder(dividingBy: H * 0.45), width: r * 2, height: r * 2))
        }
    }

    private static func drawSun(phase: Double, in ctx: CGContext, W: Double, H: Double) {
        let p = SkyRenderer.sunPosition(phase: phase, width: W, height: H)
        guard p.y < H * 0.7 else { return }
        let c = Paint(0xFFE08A)
        if let g = CGGradient(colorsSpace: space, colors: [c.cg(0.55), c.cg(0)] as CFArray, locations: nil) {
            ctx.drawRadialGradient(g, startCenter: p, startRadius: 24, endCenter: p, endRadius: 95, options: [])
        }
        ctx.setFillColor(Paint(0xFFEFB0).cg())
        ctx.fillEllipse(in: CGRect(x: p.x - 27, y: p.y - 27, width: 54, height: 54))
    }

    private static func drawClouds(sky: Paint, time t: Double, camX: Double, in ctx: CGContext, W: Double, H: Double) {
        ctx.setFillColor(sky.mix(Paint(0xFFFFFF), 0.35).cg(0.5))
        for i in 0..<4 {
            let f = Double(i), span = W + 360
            var x = (t * (2 + f * 0.7) + f * 290 - camX * 0.1).truncatingRemainder(dividingBy: span)
            if x < 0 { x += span }
            let y = H * (0.12 + f * 0.065), path = CGMutablePath()
            for (dx, w, h) in [(-45.0, 80.0, 17.0), (-12, 74, 32), (28, 92, 21)] {
                path.addRoundedRect(in: CGRect(x: x - 180 + dx, y: y - h, width: w, height: h), cornerWidth: h / 2, cornerHeight: h / 2)
            }
            ctx.addPath(path)
            ctx.fillPath()
        }
    }

    private static func drawHills(_ e: GameEngine, sky: (top: Paint, bottom: Paint, light: Double), in ctx: CGContext, W: Double, H: Double) {
        let base = [Paint(0xB64AE0), Paint(0x8E2CCB), Paint(0x6A16AE)]
        for l in 0..<3 {
            let parallax = [0.1, 0.2, 0.35][l]
            ctx.setFillColor(base[l].mix(sky.bottom, [0.42, 0.24, 0.1][l]).cg())
            ctx.beginPath()
            ctx.move(to: CGPoint(x: -5, y: H + 5))
            for x in stride(from: -5, through: W + 5, by: 5) {
                ctx.addLine(to: CGPoint(x: x, y: e.terrain.backgroundHeight(worldX: x + e.camX * parallax, layer: l) * H - e.camY * parallax * 0.3))
            }
            ctx.addLine(to: CGPoint(x: W + 5, y: H + 5))
            ctx.fillPath()
        }
    }

    // MARK: - Ground
    static func groundColor(life: Double) -> Paint {
        life < 0.35 ? Paint(0xA595AC).mix(Paint(0xE8C648), life / 0.35) : Paint(0xE8C648).mix(Paint(0x5CC92E), (life - 0.35) / 0.3)
    }

    private static func drawGround(_ e: GameEngine, light: Double, in ctx: CGContext, W: Double, H: Double) {
        let night = Paint(0x4A1C90), dim = (1 - light) * 0.28
        let edge = CGMutablePath()
        for (i, x) in stride(from: -6.0, through: W + 6, by: 3).enumerated() {
            let p = CGPoint(x: x, y: e.terrain.terrainHeight(worldX: x + e.camX) * H - e.camY * 0.5)
            i == 0 ? edge.move(to: p) : edge.addLine(to: p)
        }
        let body = edge.mutableCopy()!
        body.addLine(to: CGPoint(x: W + 6, y: H + 5))
        body.addLine(to: CGPoint(x: -6, y: H + 5))

        ctx.saveGState()
        ctx.addPath(body)
        ctx.clip()
        // One colour stop per zone, so the green spreads without an edge.
        let first = Int(floor(e.camX / GameConstants.zoneWidth)), last = Int(ceil((e.camX + W) / GameConstants.zoneWidth))
        let colors = (first...last).map { groundColor(life: e.terrain.lifeAt(worldX: Double($0) * GameConstants.zoneWidth)).mix(night, dim).cg() }
        if let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil) {
            ctx.drawLinearGradient(g, start: CGPoint(x: Double(first) * GameConstants.zoneWidth - e.camX, y: 0),
                                   end: CGPoint(x: Double(last) * GameConstants.zoneWidth - e.camX, y: 0),
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        let deep = Paint(0x5A1E78)
        if let g = CGGradient(colorsSpace: space, colors: [Paint(0xFFFFFF).cg(), Paint(0x9468BE).cg()] as CFArray, locations: nil) {
            ctx.setBlendMode(.multiply)
            ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: H * 0.62), end: CGPoint(x: 0, y: H * 1.02), options: [.drawsAfterEndLocation])
            ctx.setBlendMode(.normal)
        }
        // Stones, in the same places every time.
        for i in Int(e.camX / 46) - 1...Int((e.camX + W) / 46) + 1 {
            let f = Double(i), wx = f * 46 + abs(sin(f * 12.9)) * 30, r = 4 + abs(sin(f * 7.7)) * 8
            let y = e.terrain.terrainHeight(worldX: wx) * H - e.camY * 0.5 + 16 + abs(sin(f * 3.3)) * 62
            ctx.setFillColor(deep.cg(0.17))
            ctx.fillEllipse(in: CGRect(x: wx - e.camX - r, y: y, width: r * 2, height: r * 0.9))
        }
        ctx.restoreGState()
        ctx.addPath(edge)
        ctx.setStrokeColor(Paint(0xFFFFFF).cg(0.28))
        ctx.setLineWidth(3)
        ctx.strokePath()

        drawGrass(e, night: night, dim: dim, in: ctx, W: W, H: H)
    }

    private static func drawGrass(_ e: GameEngine, night: Paint, dim: Double, in ctx: CGContext, W: Double, H: Double) {
        let shades = [Paint(0x3FA822), Paint(0x8BE03A)]
        let paths = [CGMutablePath(), CGMutablePath()]
        // Blades are fixed to the land, not the screen, so they don't crawl as you walk.
        for i in Int(e.camX / 5)...Int((e.camX + W) / 5) + 1 {
            let wx = Double(i) * 5, life = e.terrain.lifeAt(worldX: wx)
            guard life > 0.22, e.terrain.waterAt(worldX: wx) < 0 else { continue }
            let y = e.terrain.terrainHeight(worldX: wx) * H - e.camY * 0.5 + 2, x = wx - e.camX
            let h = (7 + abs(sin(Double(i) * 12.9898)) * 15) * min(1, (life - 0.22) / 0.4)
            let lean = sin(e.time * 0.7 + wx * 0.014) * 3 + sin(Double(i) * 5.1) * 4
            let p = paths[i & 1]
            p.move(to: CGPoint(x: x - 1.8, y: y))
            p.addQuadCurve(to: CGPoint(x: x + lean, y: y - h), control: CGPoint(x: x - 1, y: y - h * 0.5))
            p.addQuadCurve(to: CGPoint(x: x + 1.8, y: y), control: CGPoint(x: x + 1.4, y: y - h * 0.5))
        }
        for k in 0..<2 {
            ctx.addPath(paths[k])
            ctx.setFillColor(shades[k].mix(night, dim).cg())
            ctx.fillPath()
        }
    }

    // MARK: - Water
    private static func drawWater(_ e: GameEngine, sky: Paint, time: Double, in ctx: CGContext, W: Double, H: Double) {
        let pool = CGMutablePath(), shine = CGMutablePath()
        for x in stride(from: 0.0, to: W, by: 3) {
            let wl = e.terrain.waterAt(worldX: x + e.camX)
            guard wl > 0 else { continue }
            let wave = sin((x + e.camX) * 0.05 + time * 1.5) * 1.2
            let y = wl * H - e.camY * 0.5 + wave, bed = e.terrain.terrainHeight(worldX: x + e.camX) * H - e.camY * 0.5
            guard bed > y else { continue }
            pool.addRect(CGRect(x: x, y: y, width: 3, height: bed - y))
            shine.addRect(CGRect(x: x, y: y, width: 3, height: min(2.5, bed - y)))
        }
        ctx.setShouldAntialias(false)
        ctx.addPath(pool)
        ctx.setFillColor(Paint(0x18B8E0).mix(sky, 0.2).cg(0.8))
        ctx.fillPath()
        ctx.addPath(shine)
        ctx.setFillColor(Paint(0xC8F6FF).cg(0.9))
        ctx.fillPath()
        ctx.setShouldAntialias(true)
    }

    // MARK: - Ash and petals in the air, fireflies at night
    private static func drawAir(_ e: GameEngine, light: Double, time t: Double, in ctx: CGContext, W: Double, H: Double) {
        for p in e.particles {
            let x = p.x - e.camX, y = p.y - e.camY * 0.25
            guard x > -10, x < W + 10 else { continue }
            let life = e.terrain.lifeAt(worldX: p.x), s = p.size + 1.6
            if life < 0.3 {
                ctx.setFillColor(Paint(0xE4D6EA).cg(0.55))
                ctx.fillEllipse(in: CGRect(x: x, y: y, width: s, height: s * 0.6))
            } else if light < 0.3 {
                let a = max(0, sin(t * p.speed + p.phase))
                ctx.setFillColor(Paint(0xF4FF8A).cg(a * 0.35))
                ctx.fillEllipse(in: CGRect(x: x - s * 1.6, y: y - s * 1.6, width: s * 3.2, height: s * 3.2))
                ctx.setFillColor(Paint(0xFBFFC0).cg(a))
                ctx.fillEllipse(in: CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s))
            } else {
                ctx.setFillColor(Paint(p.type == .ash ? 0xFFC93C : 0xFF86B4).cg(0.9))
                ctx.fillEllipse(in: CGRect(x: x, y: y, width: s * 2, height: s * 1.2))
            }
        }
    }

    // MARK: - The witness: a small figure in a yellow raincoat
    private static func drawPlayer(_ e: GameEngine, in ctx: CGContext) {
        let p = e.player, t = e.time, walk = p.isMoving ? sin(t * 10) : 0
        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y - e.camY * 0.5)
        ctx.setFillColor(Paint(0x3A0F60).cg(0.22 * p.alpha))
        ctx.fillEllipse(in: CGRect(x: -15, y: -2, width: 30, height: 7))
        ctx.scaleBy(x: p.facingRight ? 1 : -1, y: 1)
        ctx.setAlpha(p.alpha)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)

        ctx.setFillColor(Paint(0xD8203E).cg())      // boots
        for side in [-1.0, 1.0] {
            ctx.addPath(CGPath(roundedRect: CGRect(x: side * 4.5 - 3.5 + walk * side * 4, y: -9, width: 8.5, height: 9), cornerWidth: 3, cornerHeight: 3, transform: nil))
        }
        ctx.fillPath()
        ctx.translateBy(x: 0, y: p.isMoving ? -abs(walk) * 2 : sin(t * 2) * 0.5)
        ctx.setFillColor(Paint(0xFFC21A).cg())      // coat
        ctx.move(to: CGPoint(x: -4, y: -31))
        ctx.addQuadCurve(to: CGPoint(x: -12.5, y: -6), control: CGPoint(x: -10, y: -20))
        ctx.addQuadCurve(to: CGPoint(x: 12.5, y: -6), control: CGPoint(x: 0, y: -2.5))
        ctx.addQuadCurve(to: CGPoint(x: 4, y: -31), control: CGPoint(x: 10, y: -20))
        ctx.fillPath()
        ctx.move(to: CGPoint(x: -11, y: -29))       // hood, blown back to a point
        ctx.addQuadCurve(to: CGPoint(x: -13, y: -46), control: CGPoint(x: -14, y: -38))
        ctx.addQuadCurve(to: CGPoint(x: 10.5, y: -38), control: CGPoint(x: 8, y: -50))
        ctx.addQuadCurve(to: CGPoint(x: -11, y: -29), control: CGPoint(x: 11, y: -23))
        ctx.fillPath()
        ctx.setFillColor(Paint(0xFFE3C4).cg())      // face
        ctx.fillEllipse(in: CGRect(x: -2.5, y: -42, width: 12, height: 13))
        ctx.setFillColor(Paint(0x3A1030).cg())
        ctx.fillEllipse(in: CGRect(x: 2.3, y: -37.5, width: 2.1, height: 3))
        ctx.fillEllipse(in: CGRect(x: 6.3, y: -37.5, width: 2.1, height: 3))

        ctx.setStrokeColor(Paint(0xE89A00).cg())    // arm, lifted while a seed is held out
        ctx.setLineWidth(5)
        ctx.setLineCap(.round)
        let holding = e.touchInput.isHolding && e.seeds > 0 && !p.isMoving ? min(1, e.touchInput.holdTime / 0.5) : 0
        let hand = CGPoint(x: 9 + holding * 7, y: -15 - holding * 7)
        ctx.move(to: CGPoint(x: 2, y: -24))
        ctx.addLine(to: hand)
        ctx.strokePath()

        for i in 0..<p.leafCount {                  // leaves that grow on you as the land heals
            let a = Double(i) / Double(p.leafCount) * .pi * 2 + sin(t * 1.5 + Double(i)) * 0.2
            ctx.setFillColor(Paint(i % 2 == 0 ? 0x5CC92E : 0xFF6F7E).cg())
            ctx.fillEllipse(in: CGRect(x: cos(a) * 11 - 3, y: -24 + sin(a) * 16 - 2, width: 7, height: 4.6))
        }
        ctx.endTransparencyLayer()
        if holding > 0.1 { TreeRenderer.drawSeed(at: CGPoint(x: hand.x + 5, y: hand.y - 4), radius: 5.5 * holding, in: ctx) }
        ctx.restoreGState()
    }
}
