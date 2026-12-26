import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255.0,
                  green: Double((hex >> 8) & 0xFF) / 255.0,
                  blue: Double(hex & 0xFF) / 255.0,
                  opacity: alpha)
    }
}

enum Theme {
    static let bg           = Color(hex: 0xF2F3F5)
    static let card         = Color.white
    static let field        = Color(hex: 0xF1F3F6)
    static let stroke       = Color(hex: 0x101418, alpha: 0.07)
    static let strokeStrong = Color(hex: 0x101418, alpha: 0.16)
    static let text         = Color(hex: 0x11161D)
    static let textDim      = Color(hex: 0x6B7480)
    static let textFaint    = Color(hex: 0x9CA4AF)
    static let accent       = Color(hex: 0x0A84FF)
    static let accentDeep   = Color(hex: 0x0A6BD6)
    static let accentAlt    = Color(hex: 0x54B8FF)
    static let warn         = Color(hex: 0xF59E0B)

    static let cardRadius: CGFloat = 18

    static var accentGradient: LinearGradient {
        LinearGradient(colors: [accentAlt, accent],
                       startPoint: .topLeading,
                       endPoint: .bottomTrailing)
    }

    static var cardShadow: Color { Color(hex: 0x0B2A4A, alpha: 0.10) }

    // MARK: 液态玻璃

    /// 玻璃边框：左上高光、右下收暗
    static var glassStroke: LinearGradient {
        LinearGradient(stops: [
            .init(color: Color.white.opacity(0.95), location: 0),
            .init(color: Color.white.opacity(0.35), location: 0.45),
            .init(color: Color.white.opacity(0.12), location: 1)
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// 面板高光条（贴在顶部的一道亮线）
    static var glassSheen: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.85), Color.white.opacity(0.0)],
                       startPoint: .top, endPoint: .bottom)
    }

    /// 地图上下渐隐遮罩，让浮层压住底图更清楚
    static var topScrim: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.92), Color.white.opacity(0.0)],
                       startPoint: .top, endPoint: .bottom)
    }

    static var bottomScrim: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.0), Color.white.opacity(0.86)],
                       startPoint: .top, endPoint: .bottom)
    }

    /// 浮层材质底：磨砂 + 白
    static var floatingFill: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.ultraThinMaterial)
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.66))
        }
    }
}

/// 白底圆角卡片（浅色玻璃质感）
struct GlassCard<Content: View>: View {
    private let padding: CGFloat
    private let radius: CGFloat
    private let content: Content

    init(padding: CGFloat = 16, radius: CGFloat = Theme.cardRadius, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.radius = radius
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(Color.white.opacity(0.55))
                    // 顶部一道高光，玻璃感
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(Theme.glassSheen)
                        .mask(
                            LinearGradient(colors: [.white, .clear],
                                           startPoint: .top, endPoint: .center)
                        )
                        .opacity(0.5)
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.glassStroke, lineWidth: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.stroke, lineWidth: 0.8)
            )
            .shadow(color: Color(hex: 0x0B2A4A, alpha: 0.12), radius: 18, x: 0, y: 8)
    }
}

struct SectionTitle: View {
    let text: String
    let icon: String

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Theme.accent)
            Text(text)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Theme.textDim)
            Spacer()
        }
    }
}

struct StatusPill: View {
    let active: Bool
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(active ? Theme.accent : Theme.textFaint)
                .frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(active ? Theme.accent : Theme.textDim)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(active ? Theme.accent.opacity(0.10) : Theme.field))
    }
}

struct RoundIconButton: View {
    let icon: String
    var size: CGFloat = 42
    var tint: Color = Theme.text
    var background: Color = .white
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.40, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: size, height: size)
                .background(
                    ZStack {
                        Circle().fill(.ultraThinMaterial)
                        Circle().fill(background.opacity(0.72))
                    }
                )
                .overlay(Circle().strokeBorder(Theme.glassStroke, lineWidth: 1))
                .overlay(Circle().strokeBorder(Theme.stroke, lineWidth: 0.7))
                .shadow(color: Color(hex: 0x0B2A4A, alpha: 0.14), radius: 12, x: 0, y: 5)
        }
        .buttonStyle(.plain)
    }
}


/// 点按立刻有反馈的按钮样式，避免「按了没反应」的感觉
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
