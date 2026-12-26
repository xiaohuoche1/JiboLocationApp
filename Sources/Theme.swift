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
    static let bg           = Color(hex: 0x070A0F)
    static let card         = Color(hex: 0x121821)
    static let cardTop      = Color(hex: 0x18202B)
    static let stroke       = Color.white.opacity(0.06)
    static let strokeStrong = Color.white.opacity(0.14)
    static let text         = Color(hex: 0xF3F6FA)
    static let textDim      = Color(hex: 0x8C97A8)
    static let textFaint    = Color(hex: 0x596374)
    static let accent       = Color(hex: 0x2EE6A8)
    static let accentAlt    = Color(hex: 0x34C4FF)
    static let warn         = Color(hex: 0xFFB13D)

    static let cardRadius: CGFloat = 22

    static var accentGradient: LinearGradient {
        LinearGradient(colors: [accentAlt, accent],
                       startPoint: .topLeading,
                       endPoint: .bottomTrailing)
    }
}

/// 统一的深色玻璃卡片
struct GlassCard<Content: View>: View {
    private let padding: CGFloat
    private let content: Content

    init(padding: CGFloat = 18, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.cardTop, Theme.card],
                                         startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
    }
}

struct SectionTitle: View {
    let text: String
    let icon: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Theme.accent)
            Text(text)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundColor(Theme.textDim)
            Spacer()
        }
    }
}

struct StatusPill: View {
    let active: Bool
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(active ? Theme.accent : Theme.textFaint)
                .frame(width: 6, height: 6)
                .shadow(color: active ? Theme.accent.opacity(0.8) : .clear, radius: 5)
            Text(text)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(active ? Theme.accent : Theme.textDim)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            Capsule().fill(active ? Theme.accent.opacity(0.12) : Color.white.opacity(0.05))
        )
        .overlay(
            Capsule().stroke(active ? Theme.accent.opacity(0.32) : Theme.stroke, lineWidth: 1)
        )
    }
}

struct Metric: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(Theme.textFaint)
            Text(value)
                .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.text)
        }
    }
}
