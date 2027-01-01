import Foundation
import CoreGraphics

/// Central game state — owns all mutable game data and runs the simulation tick.
final class GameEngine: ObservableObject {
    private static let saveKey = "thewitness.world"

    // MARK: - Published state (drives SwiftUI redraws via TimelineView)
    let terrain: TerrainGenerator
    let player: PlayerState

    var trees: [Tree] = []
    var effects: [VisualEffect] = []
    var mycelium: [MyceliumLink] = []
    var birds: [Bird] = []
    var particles: [Particle] = []

    var seeds: Int = GameConstants.initialSeeds
    var planted: Int = 0
    var worldLife: Double = 0
    var ashCollected: Int = 0

    // Time
    var time: Double = 0
    var dayTime: Double = GameConstants.initialDayTime

    // Camera
    var camX: Double = 0
    var camY: Double = 0

    // Touch / input
    var touchInput = TouchInput()

    // MARK: - Init
    init() {
        let noise = PerlinNoise(seed: 0)
        self.terrain = TerrainGenerator(noise: noise)
        self.player = PlayerState()
        generateInitialTrees()
        generateParticles()
        restore()
    }

    // MARK: - Initial world population
    private func generateInitialTrees() {
        // The first stands beside you, so there's something to find out about at once.
        for i in 0..<400 where trees.count < 32 {
            let wx = i == 0 ? 640 : Double.random(in: 0..<GameConstants.worldWidth)
            guard terrain.waterAt(worldX: wx) < 0 else { continue }
            // Trunks that share a spot hide each other, and only one can be touched.
            guard !trees.contains(where: { abs($0.worldX - wx) < 60 }) else { continue }
            let dna = TreeDNA(
                branchAngle: 0.3 + Double.random(in: 0..<0.2),
                branchRatio: 0.6 + Double.random(in: 0..<0.1),
                depth: 3 + Int.random(in: 0..<2),
                lean: (Double.random(in: 0..<1) - 0.5) * 0.2,
                leafHue: 0,
                trunkWidth: 1.5 + Double.random(in: 0..<2),
                height: i == 0 ? 92 : 62 + Double.random(in: 0..<36)
            )
            trees.append(Tree(
                worldX: wx, baseY: 0, isDead: true, dna: dna,
                maturity: i == 0 ? 0.9 : 0.55 + Double.random(in: 0..<0.4),
                isGrowing: false, growRate: 0, hasFruit: false, touchCount: 0
            ))
        }
    }

    private func generateParticles() {
        for _ in 0..<70 {
            particles.append(Particle(
                x: Double.random(in: 0..<GameConstants.worldWidth),
                y: Double.random(in: 0..<500),
                vx: (Double.random(in: 0..<1) - 0.5) * 0.3,
                vy: Double.random(in: 0..<1) > 0.5
                    ? -0.05 - 0.1 * Double.random(in: 0..<1)
                    : 0.02 + 0.05 * Double.random(in: 0..<1),
                size: 0.5 + Double.random(in: 0..<1.5),
                type: Double.random(in: 0..<1) > 0.5 ? .ash : .leaf,
                phase: Double.random(in: 0..<Double.pi * 2),
                speed: 1 + Double.random(in: 0..<2)
            ))
        }
    }

    // MARK: - Clock
    private var lastDate: Date?
    private var unspent: Double = 0

    /// Runs as many fixed steps as real time has passed, so the world moves at the same
    /// speed on a 60 Hz and a 120 Hz screen. A long gap (app in the background) is dropped.
    func advance(to date: Date, screenW W: Double, screenH H: Double) {
        defer { lastDate = date }
        guard let last = lastDate else { update(screenW: W, screenH: H); return }
        unspent += min(0.1, max(0, date.timeIntervalSince(last)))
        while unspent >= GameConstants.dt - 1e-9 {
            unspent -= GameConstants.dt
            update(screenW: W, screenH: H)
        }
    }

    // MARK: - Main tick
    func update(screenW W: Double, screenH H: Double) {
        let dt = GameConstants.dt
        time += dt
        dayTime += dt

        // Player physics
        player.update(terrain: terrain, camX: camX, screenH: H)
        player.updateTransformation(worldLife: worldLife)

        // Camera follow. player.x is a screen position, so when the camera moves
        // the player's screen x has to move the other way, or the world drifts
        // under a player who is standing still. Before this the camera chased
        // its own movement: idle on a 393 pt iPhone the player sat at screen x
        // 500 (off screen) and slid to world x 5107 in 10 s; walking left ran
        // past the world's start without limit.
        let edge = 12.0
        let wx = max(edge, min(GameConstants.worldWidth - edge, player.x + camX))
        if wx != player.x + camX { player.vx = 0 }
        camX += (wx - W * 0.4 - camX) * 0.04
        let groundY = terrain.terrainHeight(worldX: wx) * H
        camY += ((groundY - H * 0.65) * 0.5 - camY) * 0.03
        camX = max(0, min(GameConstants.worldWidth - W, camX))
        player.x = wx - camX

        if touchInput.isHolding { touchInput.holdTime += dt }

        // Grow trees
        for i in trees.indices {
            if trees[i].isGrowing {
                trees[i].maturity += trees[i].growRate * dt
                terrain.addLife(at: trees[i].worldX, amount: trees[i].growRate * dt * 0.6, radius: 260)
                if trees[i].maturity >= 1 {
                    trees[i].isGrowing = false
                    trees[i].maturity = 1
                }
            }
            trees[i].baseY = terrain.terrainHeight(worldX: trees[i].worldX) * H
            let goal = trees[i].isDead ? max(trees[i].woken ?? 0, isReady(trees[i]) ? 0.16 : 0) : 1
            trees[i].bloom = trees[i].bloomShown + (goal - trees[i].bloomShown) * 0.05
        }

        // World life
        worldLife = terrain.computeWorldLife()

        // Update effects
        for i in effects.indices {
            effects[i].time += dt
        }
        effects.removeAll { $0.time > $0.duration }

        // Mycelium decay
        for i in mycelium.indices {
            mycelium[i].alpha -= mycelium[i].decayRate
        }
        mycelium.removeAll { $0.alpha <= 0 }

        // Birds — spawn periodically
        if Int(time) % 8 == 0 && time - floor(time) < dt {
            spawnBirds(screenH: H)
        }
        // Bird physics
        for i in birds.indices {
            birds[i].vx += (birds[i].homeX - birds[i].x + sin(time * 0.3 + birds[i].homeX) * 80) * 3e-4
                + (Double.random(in: 0..<1) - 0.5) * 0.08
            birds[i].vy += ((H * 0.25 + sin(time * 0.5 + birds[i].homeX) * H * 0.08) - birds[i].y) * 5e-4
                + (Double.random(in: 0..<1) - 0.5) * 0.04
            birds[i].vx *= 0.98
            birds[i].vy *= 0.98
            birds[i].x += birds[i].vx
            birds[i].y += birds[i].vy
            birds[i].wingPhase += birds[i].wingSpeed * dt
        }

        // Particles
        for i in particles.indices {
            particles[i].x += particles[i].vx + sin(time * 0.3 + particles[i].y * 0.01) * 0.15
            particles[i].y += particles[i].vy + sin(time + particles[i].phase) * 0.08
            if particles[i].y < -15 { particles[i].y = H * 0.6 }
            if particles[i].y > H * 0.65 { particles[i].y = -15 }
        }
    }

    /// A dead tree on ground that has recovered: touch it and it starts to wake.
    func isReady(_ tree: Tree) -> Bool {
        tree.isDead && terrain.lifeAt(worldX: tree.worldX) > GameConstants.wakingLife
    }

    /// A seed needs soil. Standing in a pool, there's only water.
    var canPlant: Bool { seeds > 0 && terrain.waterAt(worldX: plantingSpot) < 0 }

    /// Just in front of you, where you're holding the seed, and never on top of another trunk.
    private var plantingSpot: Double {
        let wx = player.x + camX
        var spot = wx + (player.facingRight ? 26 : -26)
        if let t = trees.min(by: { abs($0.worldX - spot) < abs($1.worldX - spot) }), abs(t.worldX - spot) < 32 {
            spot = t.worldX + (t.worldX > wx ? -32 : 32)
        }
        return min(GameConstants.worldWidth - 1, max(1, spot))
    }

    // MARK: - Plant seed
    func plant(screenH H: Double) {
        seeds -= 1
        planted += 1
        let wx = plantingSpot

        let dna = TreeDNA(
            branchAngle: 0.33 + Double.random(in: 0..<0.28),
            branchRatio: 0.61 + Double.random(in: 0..<0.13),
            depth: 4 + Int.random(in: 0..<2),
            lean: (Double.random(in: 0..<1) - 0.5) * 0.12,
            leafHue: Double.random(in: -8..<35),
            trunkWidth: 1.8 + Double.random(in: 0..<2),
            height: 38 + Double.random(in: 0..<55)
        )

        var rate = 0.02 + Double.random(in: 0..<0.01)
        // Near water grows faster
        let th = terrain.terrainHeight(worldX: wx)
        if [-120.0, -60, 60, 120].contains(where: { terrain.waterAt(worldX: wx + $0) > 0 }) {
            rate *= 2.5
        }

        let tree = Tree(
            worldX: wx, baseY: th * H, isDead: false, dna: dna,
            maturity: 0, isGrowing: true, growRate: rate, hasFruit: false, touchCount: 0
        )
        trees.append(tree)

        effects.append(VisualEffect(x: wx, y: player.y, duration: 1.6, type: .plant))
        terrain.addLife(at: wx, amount: 0.08, radius: 200)

        // Seed replenishment schedule (mirrors the JS setTimeout logic)
        if planted == 5 {
            giveSeeds(3, after: 5)
        }
        if planted == 10 {
            giveSeeds(4, after: 6)
        }
        if planted == 16 {
            giveSeeds(5, after: 7)
        }
    }

    /// Seeds on their way. Saved, so closing the game before they land doesn't lose them.
    private(set) var owedSeeds = 0
    private func giveSeeds(_ n: Int, after seconds: Double) {
        owedSeeds += n
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            self?.owedSeeds -= n
            self?.seeds += n
        }
    }

    // MARK: - Interact (tap)
    func interact(screenH H: Double) {
        let wx = player.x + camX

        // The nearest tree in reach answers, unless a dead one is waiting to be woken. The tree
        // you planted to help it usually stands between you, and took every touch.
        let nearest = trees.indices
            .filter { abs(trees[$0].worldX - wx) < GameConstants.reach && (trees[$0].isDead || trees[$0].maturity > 0.6) }
            .min { (isReady(trees[$0]) ? 0 : 1, abs(trees[$0].worldX - wx)) < (isReady(trees[$1]) ? 0 : 1, abs(trees[$1].worldX - wx)) }

        // Water answers only when no tree is in reach.
        let wl = terrain.waterAt(worldX: wx)
        if nearest == nil && wl > 0 {
            effects.append(VisualEffect(x: wx, y: wl * H, duration: 2, type: .water))
            for i in trees.indices {
                if abs(trees[i].worldX - wx) < 250 && trees[i].isGrowing {
                    trees[i].growRate *= 1.12
                }
            }
            terrain.addLife(at: wx, amount: 0.04, radius: 250)
            return
        }

        // Dead tree interaction
        if let idx = nearest, trees[idx].isDead {
            let tr = trees[idx]
            let ready = isReady(tr)
            effects.append(VisualEffect(
                x: tr.worldX,
                y: tr.baseY - tr.dna.height * tr.maturity,
                duration: 1.6, type: ready ? .touch : .ash
            ))
            guard ready else { ashCollected += 1; return }
            // Four touches wake it, branch by branch. Then it's a living tree like any other.
            terrain.addLife(at: tr.worldX, amount: 0.1, radius: 200)
            trees[idx].woken = (tr.woken ?? 0) + 0.25
            if trees[idx].woken! >= 1 {
                trees[idx].isDead = false
                trees[idx].isGrowing = true
                trees[idx].growRate = 0.02
                seeds += 2
            }
            return
        }

        // Living tree interaction
        if let idx = nearest {
            let tr = trees[idx]
            effects.append(VisualEffect(
                x: tr.worldX,
                y: tr.baseY - tr.dna.height * tr.maturity,
                duration: 1.6, type: .touch
            ))
            trees[idx].touchCount += 1
            terrain.addLife(at: tr.worldX, amount: 0.03, radius: 150)

            if tr.maturity > 0.8 && !tr.hasFruit && time >= (tr.restedAt ?? 0) {
                trees[idx].restedAt = time + GameConstants.fruitRest
                trees[idx].hasFruit = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
                    guard let self else { return }
                    self.seeds += 2
                    if let j = self.trees.firstIndex(where: { $0.id == tr.id }) {
                        self.trees[j].hasFruit = false
                    }
                }
            }
            if trees[idx].touchCount >= 2 {
                revealMycelium(wx: wx)
            }
            return
        }

        // Ground interaction
        effects.append(VisualEffect(x: wx, y: player.y, duration: 1, type: .ground))
        terrain.addLife(at: wx, amount: 0.02, radius: 120)
    }

    // MARK: - Mycelium network reveal
    private func revealMycelium(wx: Double) {
        let nearby = trees
            .filter { abs($0.worldX - wx) < 500 && !$0.isDead && $0.maturity > 0.3 }
            .sorted { $0.worldX < $1.worldX }
        // Each tree holds on to the next one along, never over the top of it.
        for (a, b) in zip(nearby, nearby.dropFirst()) where b.worldX - a.worldX < 350 {
            if !mycelium.contains(where: { $0.aX == a.worldX && $0.bX == b.worldX }) {
                mycelium.append(MyceliumLink(aX: a.worldX, aY: a.baseY, bX: b.worldX, bY: b.baseY))
            }
        }
    }

    // MARK: - Bird spawning
    private func spawnBirds(screenH H: Double) {
        let step = 250.0
        var wx = 0.0
        while wx < GameConstants.worldWidth {
            let count = trees.filter { abs($0.worldX - wx) < 180 && !$0.isDead && $0.maturity > 0.5 }.count
            if count >= 3 {
                let nearby = birds.filter { abs($0.homeX - wx) < 250 }.count
                if nearby < 2 {
                    birds.append(Bird(
                        x: wx,
                        y: H * 0.25 + Double.random(in: 0..<H * 0.12),
                        homeX: wx,
                        vx: (Double.random(in: 0..<1) - 0.5) * 2,
                        vy: 0,
                        wingPhase: Double.random(in: 0..<Double.pi * 2),
                        wingSpeed: 7 + Double.random(in: 0..<5),
                        size: 3 + Double.random(in: 0..<2)
                    ))
                }
            }
            wx += step
        }
    }

    /// One stride, for anyone playing with VoiceOver.
    func stride(right: Bool) {
        player.moveRight = right
        player.moveLeft = !right
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [player] in
            player.moveRight = false
            player.moveLeft = false
        }
    }

    /// What's within reach, in words.
    var surroundings: String {
        let wx = player.x + camX
        let near = trees.filter { abs($0.worldX - wx) < GameConstants.reach }.min { (isReady($0) ? 0 : 1, abs($0.worldX - wx)) < (isReady($1) ? 0 : 1, abs($1.worldX - wx)) }
        guard let near else { return terrain.waterAt(worldX: wx) > 0 ? "Standing in water." : "Open ground." }
        if near.isDead { return isReady(near) ? "A dead tree with two glowing seeds." : "A dead tree." }
        return near.maturity > 0.8 ? "A tree in full leaf." : "A young tree, growing."
    }

    func save() {
        let snapshot = WitnessSnapshot(
            zoneLevels: terrain.zoneLevels,
            player: PlayerSnapshot(
                x: player.x,
                y: player.y,
                vx: player.vx,
                vy: player.vy,
                isGrounded: player.isGrounded,
                facingRight: player.facingRight,
                alpha: player.alpha,
                leafCount: player.leafCount,
                windInfluence: player.windInfluence
            ),
            trees: trees,
            effects: effects,
            mycelium: mycelium,
            birds: birds,
            particles: particles,
            seeds: seeds,
            planted: planted,
            worldLife: worldLife,
            ashCollected: ashCollected,
            time: time,
            dayTime: dayTime,
            camX: camX,
            camY: camY,
            owedSeeds: owedSeeds
        )

        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: Self.saveKey)
    }

    func restore() {
        guard
            let data = UserDefaults.standard.data(forKey: Self.saveKey),
            let snapshot = try? JSONDecoder().decode(WitnessSnapshot.self, from: data)
        else { return }

        terrain.apply(zoneLevels: snapshot.zoneLevels)
        player.x = snapshot.player.x
        player.y = snapshot.player.y
        player.vx = snapshot.player.vx
        player.vy = snapshot.player.vy
        player.isGrounded = snapshot.player.isGrounded
        player.facingRight = snapshot.player.facingRight
        player.alpha = snapshot.player.alpha
        player.leafCount = snapshot.player.leafCount
        player.windInfluence = snapshot.player.windInfluence
        trees = snapshot.trees
        effects = snapshot.effects
        mycelium = snapshot.mycelium
        birds = snapshot.birds
        particles = snapshot.particles
        seeds = snapshot.seeds + (snapshot.owedSeeds ?? 0)
        planted = snapshot.planted
        worldLife = snapshot.worldLife
        ashCollected = snapshot.ashCollected
        time = snapshot.time
        dayTime = snapshot.dayTime
        camX = snapshot.camX
        camY = snapshot.camY

        // Fruit drops 2.5 s after a touch. If the game closed in between, drop it now,
        // or the seeds are lost and the tree never fruits again.
        for i in trees.indices where trees[i].hasFruit {
            seeds += 2
            trees[i].hasFruit = false
        }
    }

    func clearSave() {
        UserDefaults.standard.removeObject(forKey: Self.saveKey)
    }
}

private struct WitnessSnapshot: Codable {
    let zoneLevels: [Double]
    let player: PlayerSnapshot
    let trees: [Tree]
    let effects: [VisualEffect]
    let mycelium: [MyceliumLink]
    let birds: [Bird]
    let particles: [Particle]
    let seeds: Int
    let planted: Int
    let worldLife: Double
    let ashCollected: Int
    let time: Double
    let dayTime: Double
    let camX: Double
    let camY: Double
    let owedSeeds: Int?   // missing in saves from before it was added
}
