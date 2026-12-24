import SwiftUI
import Foundation

extension Color {
    /// Parse `#RRGGBB` or `#RRGGBBAA` into a SwiftUI Color. Used by generated design tokens.
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let red: Double
        let green: Double
        let blue: Double
        let alpha: Double
        switch cleaned.count {
        case 8:
            red = Double((value >> 24) & 0xFF) / 255.0
            green = Double((value >> 16) & 0xFF) / 255.0
            blue = Double((value >> 8) & 0xFF) / 255.0
            alpha = Double(value & 0xFF) / 255.0
        case 6:
            red = Double((value >> 16) & 0xFF) / 255.0
            green = Double((value >> 8) & 0xFF) / 255.0
            blue = Double(value & 0xFF) / 255.0
            alpha = 1.0
        default:
            red = 0
            green = 0
            blue = 0
            alpha = 1.0
        }
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}

/// Applies real iOS 26 Liquid Glass when available; falls back to Pi-Remote's flat token surface on older iOS.
private struct PiGlassSurfaceModifier: ViewModifier {
    let shape: AnyShape
    let fallbackFill: Color
    let fallbackStroke: Color
    let interactive: Bool
    let tint: Color?

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(glass, in: shape)
        } else {
            content
                .background(fallbackFill)
                .clipShape(shape)
                .overlay(shape.stroke(fallbackStroke, lineWidth: 0.5))
        }
    }

    @available(iOS 26.0, *)
    private var glass: Glass {
        var value = Glass.regular
        if let tint { value = value.tint(tint) }
        if interactive { value = value.interactive(true) }
        return value
    }
}

extension View {
    func piGlassSurface(
        _ shape: AnyShape,
        fallbackFill: Color,
        fallbackStroke: Color,
        interactive: Bool = false,
        tint: Color? = nil
    ) -> some View {
        modifier(PiGlassSurfaceModifier(
            shape: shape,
            fallbackFill: fallbackFill,
            fallbackStroke: fallbackStroke,
            interactive: interactive,
            tint: tint
        ))
    }
}


extension View {
    /// Flat ChatGPT-style card surface used inside sheets and secondary pages (no Liquid Glass).
    func piSheetCard(
        _ colors: PiColorTokens,
        radius: CGFloat = PiTokens.radiusCard,
        interactive: Bool = false
    ) -> some View {
        self
            .background(interactive ? colors.surface : colors.surfaceMuted)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(colors.strokeSoft, lineWidth: 0.5)
            )
    }

    /// Flat capsule pill for secondary / toolbar buttons inside sheets (no Liquid Glass).
    func piGlassPill(_ colors: PiColorTokens, interactive: Bool = true) -> some View {
        self
            .background(interactive ? colors.surface : colors.surfaceMuted)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(colors.strokeSoft, lineWidth: 0.5))
    }

    /// Flat opaque sheet backdrop matching ChatGPT sheets (no glass material).
    func piSheetBackdrop(_ colors: PiColorTokens) -> some View {
        modifier(PiSheetBackdropModifier(colors: colors))
    }
}

private struct PiSheetBackdropModifier: ViewModifier {
    let colors: PiColorTokens

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 16.4, *) {
            content
                .background(colors.canvas.ignoresSafeArea())
                .presentationBackground(colors.canvas)
                .presentationDragIndicator(.visible)
        } else {
            content
                .background(colors.canvas.ignoresSafeArea())
                .presentationDragIndicator(.visible)
        }
    }
}
