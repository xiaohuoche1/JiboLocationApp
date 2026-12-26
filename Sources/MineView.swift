import SwiftUI

struct MineView: View {
    @EnvironmentObject private var store: Store

    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 15) {

                brandCard
                developerCard
                modeCard

            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 112)
        }
    }

    private var brandCard: some View {
        GlassCard(padding: 20) {
            HStack(spacing: 15) {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Theme.accentGradient)
                        .frame(width: 62, height: 62)
                        .shadow(color: Theme.accent.opacity(0.35), radius: 14, y: 6)
                    Text("季")
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundColor(Theme.bg)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("季伯定位")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(Theme.text)
                    Text("v\(version) · 定位控制台")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundColor(Theme.textDim)
                }

                Spacer()
            }
        }
    }

    private var developerCard: some View {
        GlassCard(padding: 0) {
            HStack(spacing: 13) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                        .frame(width: 38, height: 38)
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Theme.accent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("开发者")
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Text("winaviation-tweaks")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundColor(Theme.textFaint)
                }
                Spacer()
                Text("季伯腾")
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundColor(Theme.textDim)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 15)
        }
    }

    private var modeCard: some View {
        GlassCard(padding: 0) {
            VStack(spacing: 0) {
                HStack {
                    SectionTitle(text: "生效模式", icon: "arrow.left.arrow.right")
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 12)

                ForEach(EffectMode.allCases, id: \.self) { mode in
                    ModeRow(mode: mode, current: store.mode) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            store.mode = mode
                        }
                    }
                    if mode != EffectMode.allCases.last {
                        Rectangle()
                            .fill(Theme.stroke)
                            .frame(height: 1)
                            .padding(.leading, 56)
                    }
                }

                Text(store.mode == .selected && store.enabledCount == 0
                     ? "当前为指定应用，但还没勾选任何应用 —— 去「应用选择」挑一个"
                     : "切换后立即写入配置，已打开的应用会在下次启动或收到通知时重载")
                    .font(.system(size: 10.5))
                    .foregroundColor(store.mode == .selected && store.enabledCount == 0
                                     ? Theme.warn : Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 16)
            }
        }
    }
}

struct ModeRow: View {
    let mode: EffectMode
    let current: EffectMode
    let action: () -> Void

    private var selected: Bool { mode == current }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                ZStack {
                    Circle()
                        .stroke(selected ? Color.clear : Theme.strokeStrong, lineWidth: 1.4)
                        .frame(width: 21, height: 21)
                    if selected {
                        Circle()
                            .fill(Theme.accentGradient)
                            .frame(width: 21, height: 21)
                        Circle()
                            .fill(Theme.bg)
                            .frame(width: 8, height: 8)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(mode.title)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Text(mode.detail)
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textFaint)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
