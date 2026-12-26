import SwiftUI

struct MineView: View {
    @EnvironmentObject private var store: Store

    private var writeOK: Bool {
        PrefBridge.verify(lat: store.latitude, lng: store.longitude)
    }

    private var modeHint: String {
        if store.mode == .selected {
            if store.enabledCount == 0 {
                return "已选「指定应用」但还没勾选应用 —— 去「应用选择」挑一个。"
            }
            return "系统级模拟只能全局生效；要让某几个 App 单独改定位，需要注入到这些 App（越狱侧），挑好名单我来出注入包。"
        }
        return "全局：接管系统定位，所有 App 看到的都是这份坐标。"
    }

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
            .padding(.top, 34)
            .padding(.bottom, 96)
        }
        .background(Theme.bg.ignoresSafeArea())
    }

    private var brandCard: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Theme.accentGradient)

            Circle()
                .fill(Color.white.opacity(0.13))
                .frame(width: 148, height: 148)
                .offset(x: 232, y: -58)
            Circle()
                .fill(Color.white.opacity(0.09))
                .frame(width: 96, height: 96)
                .offset(x: 186, y: 52)

            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.white.opacity(0.22))
                        .frame(width: 58, height: 58)
                    Text("季")
                        .font(.system(size: 28, weight: .heavy))
                        .foregroundColor(.white)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("季伯定位")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.white)
                    Text("v\(version) · winaviation-tweaks")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.82))
                }

                Spacer(minLength: 0)

                HStack(spacing: 5) {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 6, height: 6)
                    Text(store.simActive ? "接管中" : (store.active ? "待生效" : "未开启"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.22)))
            }
            .padding(18)
        }
        .frame(height: 96)
        .shadow(color: Theme.accent.opacity(0.30), radius: 18, x: 0, y: 9)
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

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Image(systemName: writeOK ? "checkmark.seal.fill" : "exclamationmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundColor(writeOK ? Theme.accent : Theme.warn)
                        Text(writeOK
                             ? "配置已写入 local.jibo.location"
                             : "还没写入坐标，先回地图点「保存并应用」")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(writeOK ? Theme.textDim : Theme.warn)
                    }

                    Text(modeHint)
                        .font(.system(size: 10.5))
                        .foregroundColor(Theme.textFaint)
                        .fixedSize(horizontal: false, vertical: true)
                }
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
