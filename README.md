# The Witness

<img src="docs/not-dead-yet.jpg" width="440" alt="A tree under a glass dome, bare and grey on one side and in blossom on the other, with three glowing seeds in a brass dish. The plate says NOT DEAD YET.">

<sub>An illustration, not a screenshot of the game.</sub>

You arrive in a long, dark landscape of dead trees, carrying three seeds. The obvious thing is to start with the wreckage, but touching a dead tree on barren ground gives you ash and nothing else. Plant something close by, let the ground recover, and the same dead tree begins to feed it. Use one up completely and it leaves two seeds.

The Witness is an iPhone game for people who'd rather look after a place than beat it. Growing trees bring colour back, a full-grown one gives you two more seeds, and birds arrive once three stand together. Touch a living tree twice and you see threads joining it to its neighbours. They're only a picture: the threads don't feed anything.

It counts the ash you've gathered and never tells you what the number is for. The hills are the same every time, though the trees aren't. What I don't know is whether players work out the rule about dead trees, because the game never explains it.

## Running Locally

1. Open `TheWitness.xcodeproj`
2. Select the `TheWitness` scheme
3. Run on an iPhone simulator or device

## Tests

`./scripts/test.sh` compiles the engine files (no SwiftUI views) for macOS and runs 22 checks in `Tests/main.swift`: noise is repeatable for a seed and stays in [-1, 1], terrain height stays on screen across the 5,000 pt world, zone life stays in [0, 1], an idle player stays on screen while the camera settles, walking left stops at the world's start, dead trees give their seeds, the nearer of two trees answers, closing the game early doesn't lose seeds, and ten seconds of play is ten seconds at 30, 60 and 120 Hz. GitHub Actions builds the app and runs these on every push.

The camera checks were written against a bug they caught: the camera read the player's screen position as a world position, so on a 393 pt iPhone an idle player started at screen x 500, off screen, and drifted to world x 5,107 in ten seconds.

Those checks never look at the screen, and that let a bad one through: the drawing code didn't use the clock, so on an iPhone simulator the world drew one picture and stopped, with every check passing. It was found by playing it.

## Status

Next: tests for tree growth.
