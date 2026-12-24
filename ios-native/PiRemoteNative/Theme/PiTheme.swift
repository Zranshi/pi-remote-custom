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
    /// Card surface for modal sheets: Liquid Glass on iOS 26, flat token surface on older iOS.
    func piSheetCard(
        _ colors: PiColorTokens,
        radius: CGFloat = PiTokens.radiusCard,
        interactive: Bool = false
    ) -> some View {
        piGlassSurface(
            AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous)),
            fallbackFill: colors.surfaceMuted,
            fallbackStroke: colors.strokeSoft,
            interactive: interactive
        )
        .compositingGroup()
        .shadow(color: Color.black.opacity(0.07), radius: 10, x: 0, y: 4)
    }

    /// Glass capsule pill for secondary / toolbar buttons inside sheets.
    func piGlassPill(_ colors: PiColorTokens, interactive: Bool = true) -> some View {
        piGlassSurface(
            AnyShape(Capsule()),
            fallbackFill: colors.surface,
            fallbackStroke: colors.strokeSoft,
            interactive: interactive
        )
    }

    /// Sheet backdrop: translucent Liquid Glass material on iOS 26, opaque canvas on older iOS.
    func piSheetBackdrop(_ colors: PiColorTokens) -> some View {
        modifier(PiSheetBackdropModifier(colors: colors))
    }
}

private struct PiSheetBackdropModifier: ViewModifier {
    let colors: PiColorTokens

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .background(
                    ZStack {
                        Rectangle().fill(.ultraThinMaterial)
                        LinearGradient(
                            colors: [colors.surface.opacity(0.55), colors.canvas.opacity(0.80)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                    .ignoresSafeArea()
                )
                .presentationBackground(.clear)
                .presentationDragIndicator(.visible)
        } else {
            content
                .background(colors.canvas.ignoresSafeArea())
                .presentationDragIndicator(.visible)
        }
    }
}
