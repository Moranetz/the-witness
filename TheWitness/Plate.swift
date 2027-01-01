import SwiftUI

/// The brass plate and the dish of seeds, set into the soil at the foot of the screen.
struct Plate: View {
    let engine: GameEngine
    let hint: String?
    private let ink = Color(red: 0.24, green: 0.05, blue: 0.1)

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { _ in
            HStack(alignment: .bottom) {
                if let hint {
                    Text(hint)
                        .font(.custom("Rockwell-Bold", size: 20, relativeTo: .title3))
                        .foregroundStyle(ink)
                        .padding(.horizontal, 20).padding(.vertical, 10)
                        .background(Color(red: 1, green: 0.95, blue: 0.84), in: RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(red: 0.95, green: 0.6, blue: 0.13), lineWidth: 3))
                }
                Spacer()
                dish(engine.seeds)
            }
            .padding(.horizontal, 12).padding(.bottom, 10)
        }
    }

    private func dish(_ seeds: Int) -> some View {
        VStack(spacing: 4) {
            Canvas { ctx, size in
                let w = size.width, rim = CGRect(x: 3, y: 30, width: w - 6, height: 18)
                var bowl = Path()
                bowl.move(to: CGPoint(x: rim.minX, y: rim.midY))
                bowl.addQuadCurve(to: CGPoint(x: rim.maxX, y: rim.midY), control: CGPoint(x: w / 2, y: 82))
                ctx.fill(bowl, with: .color(Color(red: 0.72, green: 0.3, blue: 0.05)))
                ctx.fill(Path(ellipseIn: rim), with: .color(Color(red: 1, green: 0.66, blue: 0.16)))
                ctx.fill(Path(ellipseIn: rim.insetBy(dx: 6, dy: 3.5)), with: .color(Color(red: 0.55, green: 0.2, blue: 0.05)))
                let shown = min(seeds, 9)
                for i in 0..<shown {
                    let back = i >= 5, n = back ? shown - 5 : min(shown, 5), k = back ? i - 5 : i
                    let x = w / 2 + (Double(k) - Double(n - 1) / 2) * 15, y = back ? 24.0 : 34.0
                    ctx.drawLayer { l in
                        l.addFilter(.shadow(color: Color(red: 1, green: 0.85, blue: 0.4), radius: 5))
                        l.fill(Path(ellipseIn: CGRect(x: x - 7, y: y - 8.5, width: 14, height: 17)), with: .color(Color(red: 1, green: 0.95, blue: 0.7)))
                    }
                }
            }
            .frame(width: 104, height: 66)
            Text(seeds == 1 ? "1 seed" : "\(seeds) seeds")
                .font(.custom("Rockwell-Bold", size: 17, relativeTo: .body))
                .foregroundStyle(.white)
        }
    }
}
