import SwiftUI

struct MineView: View {
    @EnvironmentObject private var store: Store

    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {

                brandCard
                developerCard
                modeCard

            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 96)
        }
        .background(Theme.bg.ignoresSafeArea())
    }

    private var brandCard: some View {
        GlassCard(padding: 18) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.accentGradient)
                        .frame(width: 58, height: 58)
                        .shadow(color: Theme.accent.opacity(0.30), radius: 12, x: 0, y: 6)
                    Text("季")
                        .font(.system(size: 28, weight: .heavy))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("季伯定位")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundColor(Theme.text)
                    Text("v\(version) · 定位控制台")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Theme.textDim)
                }

                Spacer()

                StatusPill(active: store.active, text: store.activeText)
            }
        }
    }

    private var developerCard: some View {
        GlassCard(padding: 0) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.field)
                        .frame(width: 36, height: 36)
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Theme.accent)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("开发者")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Text("winaviation-tweaks")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundColor(Theme.textFaint)
                }
                Spacer()
                Text("季伯腾")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.textDim)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 14)
        }
    }

    private var modeCard: some View {
        GlassCard(padding: 0) {
            VStack(spacing: 0) {
                HStack {
                    SectionTitle(text: "生效模式", icon: "arrow.left.arrow.right")
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 10)

                ForEach(EffectMode.allCases, id: \.self) { mode in
                    ModeRow(mode: mode, current: store.mode) {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            store.mode = mode
                        }
                    }
                    if mode != EffectMode.allCases.last {
                        Rectangle()
                            .fill(Theme.stroke)
                            .frame(height: 1)
                            .padding(.leading, 52)
                    }
                }

                Text(store.mode == .selected && store.enabledCount == 0
                     ? "当前为指定应用，但还没勾选任何应用 —— 去「应用选择」挑一个"
                     : "切换后立即写入配置，已打开的应用会在下次启动或收到通知时重载")
                    .font(.system(size: 10.5))
                    .foregroundColor(store.mode == .selected && store.enabledCount == 0
                                     ? Theme.warn : Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.top, 8)
                    .padding(.bottom, 14)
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
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(selected ? Color.clear : Theme.strokeStrong, lineWidth: 1.4)
                        .frame(width: 20, height: 20)
                    if selected {
                        Circle()
                            .fill(Theme.accent)
                            .frame(width: 20, height: 20)
                        Circle()
                            .fill(Color.white)
                            .frame(width: 7, height: 7)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(mode.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Text(mode.detail)
                        .font(.system(size: 11))
                        .foregroundColor(Theme.textFaint)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
