#!/bin/sh
# Compile the engine (no SwiftUI views) with the headless checks and run them on macOS.
set -e
cd "$(dirname "$0")/.."
out="${TMPDIR:-/tmp}/witness-engine-tests"
xcrun swiftc -O -o "$out" \
  TheWitness/GameModels.swift TheWitness/PerlinNoise.swift TheWitness/TerrainGenerator.swift \
  TheWitness/Player.swift TheWitness/GameEngine.swift TheWitness/Effects.swift \
  TheWitness/SkyRenderer.swift TheWitness/TreeRenderer.swift TheWitness/WorldRenderer.swift \
  Tests/main.swift
"$out"
