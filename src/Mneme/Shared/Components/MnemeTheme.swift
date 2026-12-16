import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// 全局视觉设计令牌与跨功能共享的轻量阅读容器组件。
enum MnemeTheme {
    static let accent = Color.dynamic(
        light: RGBA(hex: 0x3E4E7C),
        dark: RGBA(hex: 0x8EA0D8)
    )
    static let accentSoft = Color.dynamic(
        light: RGBA(hex: 0x3E4E7C, alpha: 0.10),
        dark: RGBA(hex: 0x8EA0D8, alpha: 0.18)
    )
    static let accentBorder = Color.dynamic(
        light: RGBA(hex: 0x3E4E7C, alpha: 0.48),
        dark: RGBA(hex: 0x8EA0D8, alpha: 0.58)
    )

    static let canvasBackground = Color.dynamic(
        light: RGBA(hex: 0xF6F5F1),
        dark: RGBA(hex: 0x14161B)
    )
    static let surface = Color.dynamic(
        light: RGBA(hex: 0xFDFCF9),
        dark: RGBA(hex: 0x1C1F27)
    )
    static let surfaceHover = Color.dynamic(
        light: RGBA(hex: 0xFFFFFF),
        dark: RGBA(hex: 0x232732)
    )
    static let inputSurface = Color.dynamic(
        light: RGBA(hex: 0xFFFFFF),
        dark: RGBA(hex: 0x181B22)
    )

    static let border = Color.dynamic(
        light: RGBA(hex: 0x262D42, alpha: 0.11),
        dark: RGBA(hex: 0xDAE0F2, alpha: 0.11)
    )
    static let borderStrong = Color.dynamic(
        light: RGBA(hex: 0x262D42, alpha: 0.22),
        dark: RGBA(hex: 0xDAE0F2, alpha: 0.22)
    )

    static let favorite = Color.dynamic(
        light: RGBA(hex: 0xB8862B),
        dark: RGBA(hex: 0xDFB45E)
    )

    enum Typography {
        static let pageTitle = Font.system(.title2, design: .serif, weight: .semibold)
        static let sheetTitle = Font.system(.title3, design: .serif, weight: .semibold)
        static let listQuestion = Font.system(.body, design: .serif, weight: .regular)
        static let detailQuestion = Font.system(.title2, design: .serif, weight: .medium)
        static let detailAnswer = Font.system(.body, design: .serif, weight: .regular)
        static let studyQuestion = Font.system(.title, design: .serif, weight: .medium)
        static let studyAnswer = Font.system(.title3, design: .serif, weight: .regular)
        static let completionTitle = Font.system(.largeTitle, design: .serif, weight: .medium)
    }
}

struct MnemeHairline: View {
    var body: some View {
        Rectangle()
            .fill(MnemeTheme.border)
            .frame(maxWidth: .infinity)
            .frame(height: thickness)
            .accessibilityHidden(true)
    }

    private var thickness: CGFloat {
#if os(macOS)
        1
#else
        0.5
#endif
    }
}

struct MnemeAnswerDivider: View {
    var body: some View {
        HStack(spacing: 10) {
            Capsule()
                .fill(MnemeTheme.accent.opacity(0.65))
                .frame(width: 32, height: 2)
            MnemeHairline()
        }
        .accessibilityHidden(true)
    }
}

struct MnemeInputContainer<Content: View>: View {
    let isFocused: Bool
    @ViewBuilder let content: Content

    init(isFocused: Bool, @ViewBuilder content: () -> Content) {
        self.isFocused = isFocused
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        content
            .background(MnemeTheme.inputSurface, in: shape)
            .overlay {
                shape.strokeBorder(
                    isFocused ? MnemeTheme.accentBorder : MnemeTheme.border,
                    lineWidth: isFocused ? 1.5 : 1
                )
            }
    }
}

extension View {
    func mnemeFolioSurface(cornerRadius: CGFloat = 14) -> some View {
        modifier(MnemeFolioSurfaceModifier(cornerRadius: cornerRadius))
    }
}

private struct MnemeFolioSurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(MnemeTheme.surface, in: shape)
            .overlay {
                shape.strokeBorder(MnemeTheme.border, lineWidth: 1)
            }
            .shadow(
                color: colorScheme == .light ? Color.black.opacity(0.04) : .clear,
                radius: 10,
                y: 3
            )
    }
}

private struct RGBA {
    let red: CGFloat
    let green: CGFloat
    let blue: CGFloat
    let alpha: CGFloat

    init(hex: UInt32, alpha: CGFloat = 1) {
        red = CGFloat((hex >> 16) & 0xFF) / 255
        green = CGFloat((hex >> 8) & 0xFF) / 255
        blue = CGFloat(hex & 0xFF) / 255
        self.alpha = alpha
    }
}

private extension Color {
    static func dynamic(light: RGBA, dark: RGBA) -> Color {
#if os(macOS)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let rgba = isDark ? dark : light
            return NSColor(
                srgbRed: rgba.red,
                green: rgba.green,
                blue: rgba.blue,
                alpha: rgba.alpha
            )
        })
#else
        Color(uiColor: UIColor { traits in
            let rgba = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: rgba.red,
                green: rgba.green,
                blue: rgba.blue,
                alpha: rgba.alpha
            )
        })
#endif
    }
}
