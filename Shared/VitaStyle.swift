#if canImport(SwiftUI)
import SwiftUI
import UIKit

extension Color {
    static let vitaInk = Color(red: 0.07, green: 0.08, blue: 0.19)
    static let vitaLime = Color(red: 0.99, green: 0.75, blue: 0.48)
    static let vitaPine = Color(red: 0.26, green: 0.25, blue: 0.65)
    static let ritualMint = Color(red: 0.78, green: 0.79, blue: 1.0)
    static let ritualGreen = adaptive(0x4238B2, 0xB1B4FF)
    static let hydrationBlue = adaptive(0x126299, 0x7ACDFF)
    static let vitaCoral = adaptive(0xB64229, 0xFFA187)
    static let vitaPurple = adaptive(0x6853A3, 0xC7B3FF)
    static let vitaPaper = adaptive(0xF4F4FF, 0x0D1020)
    static let vitaSurface = adaptive(0xFFFFFF, 0x191D33)

    private static func adaptive(_ day: Int, _ night: Int) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? night : day
            return UIColor(red: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

struct VitaBackdrop: View {
    var tint: Color = .ritualGreen
    var body: some View {
        LinearGradient(colors: [tint.opacity(0.09), .clear], startPoint: .topLeading, endPoint: .center)
            .background(Color.vitaPaper).ignoresSafeArea()
    }
}

struct VitaSurface: ViewModifier {
    var radius: CGFloat = 22
    func body(content: Content) -> some View {
        content.background(Color.vitaSurface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(Color.primary.opacity(0.055)) }
            .shadow(color: Color.vitaInk.opacity(0.045), radius: 9, y: 4)
    }
}

struct VitaGlyph: View {
    let symbol: String
    let tint: Color
    var body: some View {
        Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
            .foregroundStyle(tint).frame(width: 34, height: 34)
            .background(tint.opacity(0.115), in: RoundedRectangle(cornerRadius: 11))
            .accessibilityHidden(true)
    }
}

struct VitaRing: View {
    let fraction: Double
    let symbol: String
    let tint: Color
    var size: CGFloat = 44
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.14), lineWidth: size * 0.105)
            Circle().trim(from: 0, to: min(1, max(0, fraction)))
                .stroke(tint, style: StrokeStyle(lineWidth: size * 0.105, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.32), value: fraction)
            Image(systemName: fraction >= 1 ? "checkmark" : symbol)
                .font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(tint)
        }.frame(width: size, height: size).padding(size * 0.06).accessibilityHidden(true)
    }
}

// Draw at the actual card size to keep the illustration crisp in light and dark mode.
struct VitaLandscape: View {
    var water = false
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let sun = min(w * 0.16, h * 0.34)
            let center = CGPoint(x: w * 0.83, y: h * 0.34)
            if !water {
                for scale: CGFloat in [1.8, 1.36, 1] {
                    let d = sun * scale
                    let rect = CGRect(x: center.x - d/2, y: center.y - d/2, width: d, height: d)
                    context.fill(Path(ellipseIn: rect), with: .color(Color.vitaLime.opacity(scale == 1 ? 0.97 : 0.12)))
                }
            }
            for i in 0..<4 {
                let offset = CGFloat(i) * h * 0.115
                var path = Path()
                path.move(to: CGPoint(x: 0, y: h * 0.8 + offset))
                path.addCurve(to: CGPoint(x: w, y: h * 0.34 + offset),
                              control1: CGPoint(x: w * 0.44, y: h * (i % 2 == 0 ? 0.92 : 0.48) + offset),
                              control2: CGPoint(x: w * 0.68, y: h * (i % 2 == 0 ? 0.20 : 0.94) + offset))
                let color = water ? Color.cyan : Color.indigo
                context.stroke(path, with: .color(color.opacity(0.35)), lineWidth: 1)
                path.addLine(to: CGPoint(x: w, y: h * 1.4))
                path.addLine(to: CGPoint(x: 0, y: h * 1.4))
                path.closeSubpath()
                context.fill(path, with: .color(color.opacity(0.11)))
            }
        }
        .mask(LinearGradient(colors: [.clear, .white], startPoint: UnitPoint(x: 0.28, y: 0.5), endPoint: .trailing))
        .background(LinearGradient(colors: water ? [Color(red: 0.04, green: 0.18, blue: 0.37), Color(red: 0.03, green: 0.4, blue: 0.56)] : [.vitaInk, .vitaPine], startPoint: .leading, endPoint: .trailing))
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}
#endif
