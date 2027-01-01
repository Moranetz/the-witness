import SwiftUI

/// Main game coordinator view with touch controls.
/// Drag to walk, swipe up to jump, hold to plant, tap to touch what's beside you.
struct GameView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var engine = GameEngine()
    @StateObject private var audio = AudioEngine()

    /// How many of the three controls this player has used. Each hint goes once it's done.
    @AppStorage("thewitness.taught") private var taught = 0
    private let hints = ["Drag to walk", "Hold to plant a seed", "Tap to touch a tree"]

    // Gesture tracking
    @State private var dragStart: CGPoint? = nil
    @State private var dragCurrent: CGPoint? = nil
    @State private var longPressTimer: Timer? = nil
    @State private var touchStartTime: Date? = nil
    @State private var isTouching = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            WorldCanvasView(engine: engine)
                .ignoresSafeArea()
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            handleTouchChanged(value)
                        }
                        .onEnded { value in
                            handleTouchEnded(value)
                        }
                )
                .accessibilityElement()
                .accessibilityLabel("The land")
                .accessibilityValue("\(engine.surroundings) \(engine.seeds) seeds.")
                .accessibilityAction { act(hold: false) }
                .accessibilityAction(named: "Plant a seed") { act(hold: true) }
                .accessibilityAction(named: "Walk right") { engine.stride(right: true) }
                .accessibilityAction(named: "Walk left") { engine.stride(right: false) }

            Plate(engine: engine, hint: taught < hints.count ? hints[taught] : nil)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .allowsHitTesting(false)
        }
        .onAppear {
            audio.startAmbience()
        }
        .onDisappear {
            engine.save()
            audio.stop()
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase != .active {
                engine.save()
            }
        }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
            engine.save()
        }
    }

    /// A hold plants if there's a seed and soil for it. Anything else is a touch.
    private func act(hold: Bool) {
        let H = UIScreen.main.bounds.height
        if hold && engine.canPlant {
            engine.plant(screenH: H)
            audio.playPlant()
            if taught == 1 { taught = 2 }
        } else {
            engine.interact(screenH: H)
            audio.playInteract()
            if taught == 2 { taught = 3 }
        }
    }

    // MARK: - Touch Handling

    private func handleTouchChanged(_ value: DragGesture.Value) {
        if dragStart == nil {
            // Touch began
            dragStart = value.startLocation
            touchStartTime = Date()
            isTouching = true
            engine.touchInput.isHolding = true
            engine.touchInput.holdTime = 0
            engine.touchInput.position = value.location
        }

        dragCurrent = value.location

        // Horizontal drag controls movement
        let deltaX = value.location.x - value.startLocation.x
        let threshold: CGFloat = 15

        if deltaX > threshold {
            engine.player.moveRight = true
            engine.player.moveLeft = false
        } else if deltaX < -threshold {
            engine.player.moveLeft = true
            engine.player.moveRight = false
        } else {
            engine.player.moveLeft = false
            engine.player.moveRight = false
        }

        if taught == 0 && abs(deltaX) > threshold { taught = 1 }

        // Vertical swipe up = jump
        let deltaY = value.location.y - value.startLocation.y
        if deltaY < -40 && engine.player.isGrounded {
            engine.player.jumpPressed = true
        }
    }

    private func handleTouchEnded(_ value: DragGesture.Value) {
        let totalDrag = hypot(
            value.location.x - value.startLocation.x,
            value.location.y - value.startLocation.y
        )
        let elapsed = -(touchStartTime?.timeIntervalSinceNow ?? -1)

        // Stop movement
        engine.player.moveLeft = false
        engine.player.moveRight = false
        engine.player.jumpPressed = false

        // Determine action based on hold time and drag distance
        if totalDrag < 20 {
            // Anything shorter than a planting hold is a tap. There used to be a gap from 0.25 to
            // 0.5 seconds where a slow tap did nothing. With no seeds left, a hold is a tap too.
            act(hold: elapsed > 0.5)
        } else if value.location.y - value.startLocation.y < -40 {
            // Swipe up was jump — already handled in onChanged
        }

        engine.touchInput.isHolding = false
        engine.touchInput.holdTime = 0
        dragStart = nil
        dragCurrent = nil
        touchStartTime = nil
        isTouching = false
    }
}
