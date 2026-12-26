import SwiftUI
import UIKit

struct LocationView: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 15) {

                header
                heroCard
                editorCard
                scopeCard
                footer

            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 112)
        }
    }

    // MARK: - 顶部

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                Text("季伯定位")
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.text)
                Text("自定义坐标 · 选应用 · 一开即用")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textFaint)
            }
            Spacer()
            StatusPill(active: store.active, text: store.activeText)
        }
        .padding(.bottom, 2)
    }

    // MARK: - 坐标主卡

    private var heroCard: some View {
        GlassCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("当前自定义坐标")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Theme.textDim)
                    Spacer()
                    Image(systemName: "scope")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Theme.accent.opacity(0.9))
                }

                HStack(alignment: .bottom, spacing: 16) {
                    coordinatePair(title: "纬度 LAT", value: store.latitude)
                    Rectangle()
                        .fill(Theme.stroke)
                        .frame(width: 1, height: 34)
                        .padding(.bottom, 3)
                    coordinatePair(title: "经度 LNG", value: store.longitude)
                }

                HStack(spacing: 7) {
                    Image(systemName: "mappin.circle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.accent)
                    Text(store.placeName.isEmpty ? "未命名地点" : store.placeName)
                        .font(.system(size: 12.5))
                        .foregroundColor(Theme.textDim)
                        .lineLimit(1)
                }

                Rectangle().fill(Theme.stroke).frame(height: 1)

                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Theme.accentGradient)
                            .frame(width: 38, height: 38)
                        Image(systemName: "location.north.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(Theme.bg)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("启用自定义定位")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Theme.text)
                        Text(store.scopeText)
                            .font(.system(size: 11.5))
                            .foregroundColor(Theme.textDim)
                    }
                    Spacer()
                    Toggle("", isOn: $store.power)
                        .labelsHidden()
                        .tint(Theme.accent)
                }
            }
        }
    }

    private func coordinatePair(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(Theme.textFaint)
            Text(value)
                .font(.system(size: 19, weight: .semibold, design: .monospaced))
                .foregroundColor(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 坐标编辑

    private var editorCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 13) {
                SectionTitle(text: "修改坐标", icon: "slider.horizontal.3")

                HStack(spacing: 10) {
                    InputField(title: "纬度", text: $store.latitude, placeholder: "39.908722")
                    InputField(title: "经度", text: $store.longitude, placeholder: "116.397499")
                }

                InputField(title: "地点名称", text: $store.placeName, placeholder: "如：朔城区 · 张辽路")

                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                                    to: nil, from: nil, for: nil)
                    store.saveCoordinate()
                } label: {
                    Text("保存坐标")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.bg)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Theme.accentGradient)
                        )
                }
                .buttonStyle(.plain)

                Text("经纬度需为十进制度，纬度 ±90、经度 ±180 以内")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textFaint)
            }
        }
    }

    // MARK: - 生效范围

    private var scopeCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 13) {
                HStack {
                    SectionTitle(text: "生效范围", icon: "square.stack.3d.up.fill")
                    Text(store.mode.title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(Theme.accent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Theme.accent.opacity(0.12)))
                }

                Text(store.mode.detail)
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.textDim)
                    .fixedSize(horizontal: false, vertical: true)

                if store.mode == .selected {
                    if store.enabledApps.isEmpty {
                        Text("还没有勾选应用 · 去「应用选择」挑几个")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.warn)
                    } else {
                        FlowChips(apps: store.enabledApps)
                    }
                }

                Text("生效模式在「我的」里切换")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textFaint)
            }
        }
    }

    private var footer: some View {
        Text("配置写入 local.jibo.location，注入端收到 local.jibo.location.changed 通知后即时重载。")
            .font(.system(size: 10.5))
            .foregroundColor(Theme.textFaint)
            .padding(.horizontal, 4)
            .padding(.top, 2)
    }
}

struct InputField: View {
    let title: String
    @Binding var text: String
    var placeholder: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 10.5))
                .foregroundColor(Theme.textFaint)
            TextField(placeholder, text: $text)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.text)
                .keyboardType(.numbersAndPunctuation)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Color.black.opacity(0.25))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FlowChips: View {
    let apps: [TargetApp]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(apps) { app in
                HStack(spacing: 6) {
                    Text(app.glyph)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Theme.bg)
                        .frame(width: 17, height: 17)
                        .background(Circle().fill(Color(hex: app.tint)))
                    Text(app.name)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Theme.text)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.06)))
                .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
            }
        }
    }
}
