import SwiftUI

/// Build 28 (Jeff 2026-12-01): rule-of-thirds lines, a level line, and cross hairs on the focus point.

/// Two lines across and two down, dividing the picture into thirds.
struct ThirdsGrid: View {
    var body: some View {
        GeometryReader { geo in
            Path { p in
                let w = geo.size.width, h = geo.size.height
                for i in 1...2 {
                    let x = w * CGFloat(i) / 3, y = h * CGFloat(i) / 3
                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: h))
                    p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: w, y: y))
                }
            }
            .stroke(Color.white.opacity(0.35), lineWidth: 0.75)
        }
        .allowsHitTesting(false)
    }
}

/// The horizon line: white while tilted, yellow when level (within 1 degree). Short fixed marks show where level is.
struct LevelLine: View {
    @ObservedObject var level: MotionLevel
    var body: some View {
        let off = MotionLevel.difference(level.roll, level.quadrant)
        let isLevel = abs(off) < 1
        let color: Color = isLevel ? .yellow : .white
        ZStack {
            HStack(spacing: 120) {
                Rectangle().fill(color).frame(width: 28, height: 1.5)
                Rectangle().fill(color).frame(width: 28, height: 1.5)
            }
            .rotationEffect(.degrees(-level.quadrant))
            Rectangle().fill(color).frame(width: isLevel ? 176 : 110, height: 1.5)
                .rotationEffect(.degrees(-level.roll))
        }
        .opacity(level.flat ? 0 : 0.9)
        .animation(.easeOut(duration: 0.1), value: level.roll)
        .allowsHitTesting(false)
    }
}

/// Cross hairs on the spot the camera is focusing on. Stays there until the next tap. Yellow with a padlock when focus and
/// exposure are held there.
struct FocusCrosshair: View {
    let held: Bool
    var body: some View {
        ZStack {
            Circle().stroke(Color.yellow, lineWidth: 1.5).frame(width: 46, height: 46)
            Rectangle().fill(Color.yellow).frame(width: 1.5, height: 66)
            Rectangle().fill(Color.yellow).frame(width: 66, height: 1.5)
            Circle().fill(Color.yellow).frame(width: 4, height: 4)
            if held {
                Image(systemName: "lock.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(.black)
                    .padding(4).background(Color.yellow, in: Circle()).offset(x: 30, y: -30)
            }
        }
        .shadow(color: .black.opacity(0.5), radius: 1)
        .allowsHitTesting(false)
    }
}
