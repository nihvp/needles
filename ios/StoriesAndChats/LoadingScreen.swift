import SwiftUI

/// Covers the app until Instagram has loaded: two needles and a thread that make an N.
/// LoadingScreen.java draws the same thing on Android, with the same numbers.
struct LoadingScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private static let sewingSeconds = 1.1

    var body: some View {
        GeometryReader { area in
            // Drawn for the 402 x 781 points between the bars of a phone, then scaled to fit.
            let scale = min(area.size.width / 402, area.size.height / 781, 1.25)
            let center = CGPoint(x: area.size.width / 2, y: area.size.height / 2 - 51.5 * scale)

            ZStack(alignment: .topLeading) {
                TimelineView(.animation(paused: reduceMotion)) { timeline in
                    let seconds = reduceMotion ? Self.sewingSeconds : timeline.date.timeIntervalSince(start)
                    Canvas { context, _ in
                        context.translateBy(x: center.x, y: center.y)
                        context.scaleBy(x: scale, y: scale)
                        drawThread(in: context, after: seconds)
                        drawNeedles(in: context)
                    }
                }

                Image(decorative: "Wordmark")
                    .resizable()
                    .frame(width: 136 * scale, height: 30 * scale)
                    .offset(x: center.x - 107 * scale, y: center.y + 234.55 * scale)

                Text("Unofficial app. Opens Instagram’s website in a built-in browser.")
                    .font(.caption2)
                    .opacity(0.76)
                    .multilineTextAlignment(.center)
                    .frame(width: 200)
                    .padding(.bottom, area.safeAreaInsets.bottom > 0 ? 0 : 20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .foregroundStyle(Color("BrandInk"))
        .background(Color("BrandBackground"), ignoresSafeAreaEdges: .all)
        .onAppear { start = Date() }
    }

    /// The thread is sewn in once, then sways until Instagram has loaded.
    private func drawThread(in context: GraphicsContext, after seconds: Double) {
        let part = min(1, max(0, seconds / Self.sewingSeconds))
        let sewn = part * part * (3 - 2 * part)
        let swaying = max(0, seconds - Self.sewingSeconds)
        let pull = (1 - cos(swaying * 1.4)) / 2
        let x = 24 - 26 * pull
        let y = 218 - 17 * pull

        var thread = Path()
        thread.move(to: CGPoint(x: -141, y: -253))
        thread.addCurve(
            to: CGPoint(x: 141, y: 253),
            control1: CGPoint(x: x, y: -y),
            control2: CGPoint(x: -x, y: y)
        )
        context.stroke(
            thread.trimmedPath(from: 0, to: sewn),
            with: .color(Color("BrandInk")),
            style: StrokeStyle(lineWidth: 6.4, lineCap: .round)
        )
    }

    private func drawNeedles(in context: GraphicsContext) {
        let left = Self.needle.applying(CGAffineTransform(translationX: -134, y: -332))
        let right = left.applying(CGAffineTransform(rotationAngle: .pi)) // the same one, turned around
        for needle in [left, right] {
            context.fill(needle, with: .color(Color("BrandInk")), style: FillStyle(eoFill: true))
        }
    }

    /// One needle, pointing down from 0,0, with its eye cut out.
    private static let needle = Path { path in
        let curves: [[CGFloat]] = [
            [7.46, 0, 13.5, 7.86, 13.5, 17.55], // head
            [13.5, 122.4, 8.6, 114.3, 8.6, 219.1], // neck
            [8.6, 234.6, 8.6, 250.1, 8.6, 265.6], // body
            [8.6, 484.7, 3.44, 560.4, 0, 664], // point
            [-3.44, 560.4, -8.6, 484.7, -8.6, 265.6], // and back up the other side
            [-8.6, 250.1, -8.6, 234.6, -8.6, 219.1],
            [-8.6, 114.3, -13.5, 122.4, -13.5, 17.55],
            [-13.5, 7.86, -7.46, 0, 0, 0],
        ]
        path.move(to: .zero)
        for c in curves {
            path.addCurve(
                to: CGPoint(x: c[4], y: c[5]),
                control1: CGPoint(x: c[0], y: c[1]),
                control2: CGPoint(x: c[2], y: c[3])
            )
        }
        path.closeSubpath()
        path.addRoundedRect(
            in: CGRect(x: -4.7, y: 23, width: 9.4, height: 115),
            cornerSize: CGSize(width: 4.7, height: 4.7)
        )
    }
}
