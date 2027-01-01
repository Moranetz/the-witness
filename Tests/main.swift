// Headless engine checks. Compiles the engine sources for macOS and runs frames
// with no UI: scripts/test.sh. Exits non-zero on the first failure.
import Foundation
import CoreGraphics

var failures = 0
func check(_ ok: Bool, _ msg: String) {
    print("\(ok ? "PASS" : "FAIL")  \(msg)")
    if !ok { failures += 1 }
}

let W = 393.0, H = 852.0   // iPhone 15/16 points

// 1. Noise is deterministic for a seed and differs across seeds.
let a = PerlinNoise(seed: 7), b = PerlinNoise(seed: 7), c = PerlinNoise(seed: 8)
let samples = stride(from: 0.0, to: 40.0, by: 0.37).map { ($0, $0 * 0.61) }
check(samples.allSatisfy { a.noise2D($0.0, $0.1) == b.noise2D($0.0, $0.1) }, "same seed, same noise")
check(samples.contains { a.noise2D($0.0, $0.1) != c.noise2D($0.0, $0.1) }, "different seed, different noise")
check(samples.allSatisfy { abs(a.noise2D($0.0, $0.1)) <= 1.0 }, "noise2D stays within [-1, 1]")

// 2. Terrain height stays on screen across the whole world.
let terrain = TerrainGenerator(noise: PerlinNoise(seed: 0))
let heights = stride(from: 0.0, through: GameConstants.worldWidth, by: 5).map { terrain.terrainHeight(worldX: $0) }
check(heights.min()! > 0.3 && heights.max()! < 0.95, "terrain height within (0.3, 0.95): \(String(format: "%.3f…%.3f", heights.min()!, heights.max()!))")

// 3. Life spreads, stays in [0, 1], and lifeAt never leaves that range.
terrain.addLife(at: 2500, amount: 0.9, radius: 300)
terrain.addLife(at: 2500, amount: 0.9, radius: 300)
check(terrain.zoneLevels.allSatisfy { $0 >= 0 && $0 <= 1 }, "zone life clamped to [0, 1]")
let probes = stride(from: -200.0, through: GameConstants.worldWidth + 200, by: 7).map { terrain.lifeAt(worldX: $0) }
check(probes.allSatisfy { $0 >= 0 && $0 <= 1 }, "lifeAt within [0, 1], including past both world edges")

UserDefaults.standard.removeObject(forKey: "thewitness.world")   // start from a new world

// 4. Standing still, the camera settles and the player stays on screen.
let engine = GameEngine()
for _ in 0..<600 { engine.update(screenW: W, screenH: H) }   // 10 s at 60 fps
let worldX = engine.player.x + engine.camX
check(engine.player.x >= 0 && engine.player.x <= W, "idle player on screen after 10 s: screen x \(Int(engine.player.x)) of \(Int(W))")
check(worldX < 1000, "idle player has not drifted across the world: world x \(Int(worldX))")
let camBefore = engine.camX
for _ in 0..<60 { engine.update(screenW: W, screenH: H) }
check(abs(engine.camX - camBefore) < 1, "idle camera is still: moved \(String(format: "%.1f", engine.camX - camBefore)) pt in 1 s")

// 5. Walking left from the start stops at the world's edge, on screen.
let e2 = GameEngine()
e2.player.moveLeft = true
for _ in 0..<900 { e2.update(screenW: W, screenH: H) }
check(e2.player.x + e2.camX >= 0, "walking left stops at world x >= 0: \(Int(e2.player.x + e2.camX))")
check(e2.player.x >= 0, "walking left keeps the player on screen: screen x \(Int(e2.player.x))")

// 6. A dead tree on living ground can be used up, and gives two seeds once.
func tree(at wx: Double, dead: Bool, maturity: Double) -> Tree {
    Tree(worldX: wx, baseY: 0, isDead: dead,
         dna: TreeDNA(branchAngle: 0.4, branchRatio: 0.65, depth: 4, lean: 0, leafHue: 0, trunkWidth: 2, height: 50),
         maturity: maturity, isGrowing: false, growRate: 0, hasFruit: false, touchCount: 0)
}
let e3 = GameEngine()
let here = e3.player.x + e3.camX
e3.trees = [tree(at: here, dead: true, maturity: 0.6)]
e3.interact(screenH: H)
check(e3.trees[0].isDead && e3.ashCollected == 1 && e3.seeds == GameConstants.initialSeeds, "dead tree on barren ground gives only ash")
for _ in 0..<4 { e3.terrain.addLife(at: here, amount: 0.9, radius: 400) }
for _ in 0..<3 { e3.interact(screenH: H) }
check(e3.trees[0].isDead && e3.seeds == GameConstants.initialSeeds, "three touches aren't enough to wake it")
e3.interact(screenH: H)
check(!e3.trees[0].isDead, "the fourth touch brings it back to life")
for _ in 0..<40 { e3.interact(screenH: H) }
check(e3.seeds == GameConstants.initialSeeds + 2, "dead tree on living ground gives 2 seeds once: \(e3.seeds - GameConstants.initialSeeds)")

// 7. With a dead and a living tree in reach, the nearer one answers.
let e4 = GameEngine()
let at4 = e4.player.x + e4.camX
e4.trees = [tree(at: at4 + 30, dead: true, maturity: 0.8), tree(at: at4 + 2, dead: false, maturity: 1)]
e4.interact(screenH: H)
check(e4.trees[1].touchCount == 1 && e4.ashCollected == 0, "the nearer tree is the one touched")

for _ in 0..<4 { e4.terrain.addLife(at: at4, amount: 0.9, radius: 400) }
e4.interact(screenH: H)
check(e4.trees[0].woken == 0.25 && e4.trees[1].touchCount == 1, "a dead tree ready to wake answers before a nearer living one")

// 8. Leaving before the fruit drops doesn't lose the seeds or the tree.
let e5 = GameEngine()
e5.trees = [tree(at: e5.player.x + e5.camX, dead: false, maturity: 1)]
e5.interact(screenH: H)
check(e5.trees[0].hasFruit, "a full-grown tree fruits when touched")
e5.trees[0].hasFruit = false
e5.interact(screenH: H)
check(!e5.trees[0].hasFruit, "it doesn't fruit again straight away")
for _ in 0..<(31 * 60) { e5.update(screenW: W, screenH: H) }
e5.interact(screenH: H)
check(e5.trees[0].hasFruit, "half a minute later it does")
e5.save()
let e6 = GameEngine()
check(e6.seeds == GameConstants.initialSeeds + 2 && !e6.trees[0].hasFruit, "seeds and tree survive leaving early: \(e6.seeds) seeds")
e6.clearSave()

// 9. Ten seconds is ten seconds on any screen, and time away doesn't count.
func worldTime(fps: Double) -> Double {
    let e = GameEngine(), t0 = Date(timeIntervalSince1970: 0)
    for i in 0...Int(10 * fps) { e.advance(to: t0.addingTimeInterval(Double(i) / fps), screenW: W, screenH: H) }
    return e.time
}
let speeds = [30.0, 60, 120].map(worldTime)
check(speeds.allSatisfy { abs($0 - 10) < 0.05 }, "10 s of play is 10 s at 30, 60 and 120 Hz: \(speeds.map { String(format: "%.2f", $0) })")
let e7 = GameEngine()
e7.advance(to: Date(timeIntervalSince1970: 0), screenW: W, screenH: H)
e7.advance(to: Date(timeIntervalSince1970: 3600), screenW: W, screenH: H)
check(e7.time < 0.2, "an hour in the background isn't played through at once")

// 10. The bonus for the fifth planting survives closing the game before it lands.
let e8 = GameEngine()
e8.seeds = 5
for _ in 0..<5 { e8.plant(screenH: H) }
check(e8.seeds == 0 && e8.owedSeeds == 3, "the fifth planting owes three seeds")
e8.save()
check(GameEngine().seeds == 3, "owed seeds arrive after reopening")
e8.clearSave()

// 11. A grown tree beside water still gives fruit; water answers when no tree is in reach.
let e9 = GameEngine()
let wet = stride(from: 0.0, to: 20000, by: 25).first { e9.terrain.waterAt(worldX: $0) > 0 }
if let wet {
    e9.camX = wet - e9.player.x
    e9.player.y = e9.terrain.waterAt(worldX: wet) * H
    e9.trees = [tree(at: wet, dead: false, maturity: 1)]
    e9.interact(screenH: H)
    check(e9.trees[0].hasFruit, "a grown tree by the water fruits when touched")
    e9.trees = []
    e9.effects = []
    e9.interact(screenH: H)
    check(e9.effects.count == 1, "open water still ripples")
} else { check(false, "found water to test beside") }

// 12. Pools lie in the hollows, below the land around them, and a seed can't be planted in one.
let water = stride(from: 0.0, to: GameConstants.worldWidth, by: 10).filter { terrain.waterAt(worldX: $0) > 0 }
check(!water.isEmpty && water.count < 200, "part of the world is under water: \(water.count) of 500 spots")
check(water.allSatisfy { terrain.terrainHeight(worldX: $0) > terrain.waterAt(worldX: $0) }, "every pool has ground beneath it")
let e10 = GameEngine()
let middle = water.first { terrain.waterAt(worldX: $0 + 26) > 0 }!
e10.camX = middle - e10.player.x
check(!e10.canPlant, "no planting in a pool")
e10.camX = 0
check(e10.canPlant, "dry ground takes a seed")

// 13. The opening can be worked out: one seed beside the first dead tree makes it ready.
let e11 = GameEngine()
check(e11.trees.contains { abs($0.worldX - 640) < 1 && $0.isDead } && !e11.trees.contains { e11.isReady($0) }, "a dead tree stands near the start, not ready yet")
while e11.player.x + e11.camX < 600 { e11.player.moveRight = true; e11.update(screenW: W, screenH: H) }
e11.player.moveRight = false
e11.plant(screenH: H)
var waited = 0.0
while !e11.isReady(e11.trees[0]), waited < 120 { e11.update(screenW: W, screenH: H); waited += GameConstants.dt }
check(waited < 45, "it's ready \(Int(waited)) s after planting next to it")
while e11.trees.contains(where: \.isGrowing), waited < 200 { e11.update(screenW: W, screenH: H); waited += GameConstants.dt }
check(e11.trees.last!.maturity == 1, "a planted tree grows all the way")
check(e11.trees.dropLast().allSatisfy { abs($0.worldX - e11.trees.last!.worldX) >= 28 }, "a seed isn't planted on top of another trunk")

// 14. The picture moves, and a woken tree changes it.
func picture(_ e: GameEngine) -> Data {
    let c = CGContext(data: nil, width: 400, height: 200, bitsPerComponent: 8, bytesPerRow: 1600, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x: 0, y: 200)
    c.scaleBy(x: 0.47, y: -0.5)
    WorldRenderer.draw(e, still: false, in: c, W: 852, H: 393)
    return Data(bytes: c.data!, count: 320000)
}
let e12 = GameEngine()
e12.update(screenW: 852, screenH: 393)
let before = picture(e12)
check(before == picture(e12), "the same moment draws the same picture")
e12.trees[0].bloom = 1
check(before != picture(e12), "blossom shows")
let still = picture(e12)
for _ in 0..<30 { e12.update(screenW: 852, screenH: 393) }
check(still != picture(e12), "half a second later the world has moved")

print(failures == 0 ? "\nALL PASS" : "\n\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
