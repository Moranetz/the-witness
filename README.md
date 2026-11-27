# The Witness

The Witness is a contemplative SwiftUI side-scrolling platformer built around procedural terrain, seed planting, and mycelium-flavored ecological feedback loops.

The project is less interested in twitch mastery than in world response: plant something, alter the landscape, watch the environment answer back.

## Current Shape

- procedural terrain and world rendering
- seed planting and ecological feedback
- fractal tree generation and visual effects
- native SwiftUI game shell with touch controls

## Why It’s Interesting

The central pleasure is systems intimacy:

- the world is generated, not just drawn
- planting changes the scene instead of merely incrementing inventory
- the ecology is part of the mechanic, not background dressing

## Running Locally

1. Open `TheWitness.xcodeproj`
2. Select the `TheWitness` scheme
3. Run on an iPhone simulator or device

## Tests

`./scripts/test.sh` compiles the engine files (no SwiftUI views) for macOS and runs 11 checks in `Tests/main.swift`: noise is repeatable for a seed and stays in [-1, 1], terrain height stays on screen across the 5,000 pt world, zone life stays in [0, 1], an idle player stays on screen while the camera settles, and walking left stops at the world's start. GitHub Actions builds the app and runs these on every push.

The camera checks were written against a bug they caught: the camera read the player's screen position as a world position, so on a 393 pt iPhone an idle player started at screen x 500, off screen, and drifted to world x 5,107 in ten seconds.

## Status

Next: tests for tree growth and the snapshot save and restore.
