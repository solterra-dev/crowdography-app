import SwiftUI

/// One Crowdography mark: the C with its opening to the right, and the dot in its middle. Drawn from the official icon:
/// the C's outer edge is radius 1, its inner edge 0.811, and its opening spans 38.5 degrees either side of straight right.
struct CMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let r = min(rect.width, rect.height) / 2, c = CGPoint(x: rect.midX, y: rect.midY), inner = r * 0.811
        var p = Path()
        p.addArc(center: c, radius: r, startAngle: .degrees(38.5), endAngle: .degrees(321.5), clockwise: false)
        p.addArc(center: c, radius: inner, startAngle: .degrees(321.5), endAngle: .degrees(38.5), clockwise: true)
        p.closeSubpath()
        return p
    }
}

/// The Crowds tab icon (Jeff 2026-12-01): six Crowdography marks in a ring, each opening turned toward the middle, a crowd
/// facing each other. When the tab is selected a large green dot sits in the middle.
struct CrowdMark: View {
    var size: CGFloat = 26
    var selected: Bool
    static let green = Color(red: 0.184, green: 0.722, blue: 0.31)

    var body: some View {
        let mark = size * 0.2775, ring = size * 0.356
        ZStack {
            ForEach(0..<6, id: \.self) { i in
                let a = Double(i) * 60 - 90
                ZStack {
                    CMarkShape().fill(selected ? Theme.ink : Theme.tan)
                    Circle().fill(selected ? Theme.red : Theme.tan).frame(width: mark * 0.7135, height: mark * 0.7135)
                }
                .frame(width: mark, height: mark)
                .rotationEffect(.degrees(a + 180))
                .offset(x: ring * cos(a * .pi / 180), y: ring * sin(a * .pi / 180))
            }
            if selected { Circle().fill(Self.green).frame(width: size * 0.3136, height: size * 0.3136) }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
