// Headless engine checks. Compiles the engine sources for macOS and runs frames
// with no UI: scripts/test.sh. Exits non-zero on the first failure.
import Foundation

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

print(failures == 0 ? "\nALL PASS" : "\n\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
