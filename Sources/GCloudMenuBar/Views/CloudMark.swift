import SwiftUI

struct CloudMark: View {
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 32, y: size.height / 26)
            var crown = Path()
            crown.move(to: CGPoint(x: 6, y: 11))
            crown.addCurve(to: CGPoint(x: 26, y: 11), control1: CGPoint(x: 8, y: 0),
                           control2: CGPoint(x: 24, y: 0))
            context.stroke(crown, with: .color(Color(red: 0.92, green: 0.26, blue: 0.21)), lineWidth: 5.5)

            var right = Path()
            right.move(to: CGPoint(x: 16, y: 23))
            right.addLine(to: CGPoint(x: 23, y: 23))
            right.addArc(center: CGPoint(x: 23, y: 16.5), radius: 6.5,
                         startAngle: .degrees(90), endAngle: .degrees(-90), clockwise: true)
            context.stroke(right, with: .color(Color(red: 0.26, green: 0.52, blue: 0.96)), lineWidth: 5)

            var base = Path()
            base.move(to: CGPoint(x: 16, y: 23))
            base.addLine(to: CGPoint(x: 9, y: 23))
            base.addArc(center: CGPoint(x: 9, y: 16.5), radius: 6.5,
                        startAngle: .degrees(90), endAngle: .degrees(140), clockwise: false)
            context.stroke(base, with: .color(Color(red: 0.20, green: 0.66, blue: 0.33)), lineWidth: 5)

            var left = Path()
            left.addArc(center: CGPoint(x: 9, y: 16.5), radius: 6.5,
                        startAngle: .degrees(139), endAngle: .degrees(315), clockwise: false)
            context.stroke(left, with: .color(Color(red: 0.98, green: 0.74, blue: 0.02)), lineWidth: 5)
        }
    }
}
