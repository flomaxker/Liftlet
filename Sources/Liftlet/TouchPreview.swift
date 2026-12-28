import SwiftUI
import SwipeCore

// Drawing coordinates match the 482-point window. The mouse faces the top right.
struct TouchPreview: Equatable {
    var left = CGPoint(x: 386, y: 60)
    var right = CGPoint(x: 410, y: 74)
    var count = 0

    init(_ fingers: [Finger] = [], reversed: Bool = false) {
        if reversed {
            left = CGPoint(x: 351, y: 109)
            right = CGPoint(x: 375, y: 123)
        }
        let sorted = fingers.sorted { $0.x < $1.x }
        count = min(sorted.count, 2)
        func point(_ f: Finger) -> CGPoint {
            let x = min(1, max(0, f.x)) - 0.5
            let y = min(1, max(0, f.y)) - 0.5
            return CGPoint(x: 390 + 47*x + 58*y, y: 90 + 29*x - 84*y)
        }
        if let first = sorted.first { left = point(first) }
        if count == 2 { right = point(sorted[1]) }
    }
}

struct MouseArtwork: View, Animatable {
    var preview: TouchPreview
    var reversed: Bool
    var dark: Bool
    var connected: Bool

    nonisolated var animatableData: AnimatablePair<CGPoint.AnimatableData, CGPoint.AnimatableData> {
        get { .init(preview.left.animatableData, preview.right.animatableData) }
        set {
            preview.left.animatableData = newValue.first
            preview.right.animatableData = newValue.second
        }
    }

    var body: some View {
        Canvas { context, _ in
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
            let shell = Path { p in
                p.move(to: point(450,60))
                p.addCurve(to: point(413,119), control1: point(445,77), control2: point(432,86))
                p.addCurve(to: point(346,147), control1: point(396,145), control2: point(385,167))
                p.addCurve(to: point(345,78), control1: point(314,132), control2: point(325,110))
                p.addCurve(to: point(413,28), control1: point(366,46), control2: point(384,25))
                p.addCurve(to: point(450,60), control1: point(435,30), control2: point(456,41))
                p.closeSubpath()
            }
            let glass: [Color] = dark
                ? [Color(hex: 0x5782db), Color(hex: 0x13245a), Color(hex: 0x06102a), Color(hex: 0x293d9a)]
                : [Color(hex: 0xe7f5ff), Color(hex: 0xa2c8ef), Color(hex: 0x80b6de), Color(hex: 0xe3edff)]
            let edge: [Color] = [Color(hex: 0xb7f5ff),Color(hex: 0x5c99ff),Color(hex: 0x684dff)]
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: Color(hex: 0x2167c7).opacity(0.35), radius: 11, y: 5))
                layer.fill(shell.offsetBy(dx: 0, dy: 3), with: .linearGradient(Gradient(colors: edge),
                           startPoint: point(355,93), endPoint: point(392,153)))
            }
            context.fill(shell, with: .linearGradient(Gradient(colors: glass), startPoint: point(350,48), endPoint: point(426,128)))
            context.drawLayer { layer in
                layer.clip(to: shell)
                let shine = Path { p in
                    p.move(to: point(321,125))
                    p.addCurve(to: point(457,49), control1: point(369,100), control2: point(421,74))
                    p.addLine(to: point(458,19))
                    p.addLine(to: point(320,19))
                    p.closeSubpath()
                }
                layer.fill(shine, with: .linearGradient(Gradient(colors: [.white.opacity(0.5), .white.opacity(0.02), .white.opacity(0.17)]), startPoint: point(325,68), endPoint: point(450,68)))
                layer.stroke(shell, with: .color(.white.opacity(0.16)), lineWidth: 6)
            }
            context.stroke(shell, with: .linearGradient(Gradient(colors: edge), startPoint: point(360,57), endPoint: point(432,101)), lineWidth: 1.5)
            context.stroke(shell.offsetBy(dx:0, dy:2), with: .color(.white.opacity(0.55)), lineWidth: 0.7)

            let teal = Color(hex: dark ? 0x31ffe5 : 0x00c5ae)
            func trace(_ end: CGPoint, _ offset: CGFloat) {
                let origin = reversed ? point(466, 18 + offset) : point(139, 154 + offset)
                let curve = Path { p in
                    p.move(to: origin)
                    if reversed {
                        p.addCurve(to: end, control1: point(424, 26 + offset), control2: point(end.x + 23, end.y - 36))
                    } else {
                        p.addCurve(to: end, control1: point(234, 151 + offset), control2: point(end.x - 56, end.y + 59))
                    }
                }
                let paint = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [.clear, teal.opacity(0.22), teal]), startPoint: origin, endPoint: end)
                for radius: CGFloat in [7, 2] {
                    context.drawLayer { layer in
                        layer.addFilter(.blur(radius: radius))
                        layer.stroke(curve, with: paint, lineWidth: radius + 1)
                    }
                }
                context.stroke(curve, with: paint, lineWidth: 1.3)
                let halo = CGRect(x:end.x-21,y:end.y-21,width:42,height:42)
                context.fill(Path(ellipseIn: halo), with: .radialGradient(Gradient(colors: [teal,teal.opacity(0.3),.clear]), center:end, startRadius:2, endRadius:21))
                let dot = Path(ellipseIn: halo.insetBy(dx:16.5,dy:16.5))
                context.fill(dot, with: .color(Color(hex: 0xa7fff1)))
                context.stroke(dot, with: .color(.white), lineWidth:0.65)
            }
            if connected {
                trace(preview.left, 0)
                if preview.count != 1 { trace(preview.right, 10) }
            }
        }
        .frame(width: 482, height: 174)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
