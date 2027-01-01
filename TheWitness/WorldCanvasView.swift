import SwiftUI

/// TimelineView + Canvas that renders the full scene each frame.
struct WorldCanvasView: View {
    let engine: GameEngine
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        TimelineView(.animation) { timeline in
            // Canvas redraws only when something it uses changes. The engine is one reference,
            // so without the date in here the world drew a single frame and stopped.
            let now = timeline.date
            Canvas { ctx, size in
                let W = size.width
                let H = size.height

                // Tick the simulation
                engine.advance(to: now, screenW: W, screenH: H)

                ctx.withCGContext { WorldRenderer.draw(engine, still: still, in: $0, W: W, H: H) }
            }
        }
    }
}
