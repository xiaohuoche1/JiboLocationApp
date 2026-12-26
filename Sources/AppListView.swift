import SwiftUI

struct AppListView: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 15) {

                header
                quickActions
                listCard
                hintCard

            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 112)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                Text("应用选择")
                    .font(.system(size: 25, weight: .bold, design: .rounded))
                    .foregroundColor(Theme.text)
                Text("勾选的应用才使用自定义坐标")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textFaint)
            }
            Spacer()
            Text("已选 \(store.enabledCount)")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.accent)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Capsule().fill(Theme.accent.opacity(0.12)))
                .overlay(Capsule().stroke(Theme.accent.opacity(0.3), lineWidth: 1))
        }
        .padding(.bottom, 2)
    }

    private var quickActions: some View {
        HStack(spacing: 10) {
            actionButton(title: "全选", icon: "checkmark.circle") {
                withAnimation(.easeInOut(duration: 0.2)) { store.selectAll() }
            }
            actionButton(title: "清空", icon: "circle.slash") {
                withAnimation(.easeInOut(duration: 0.2)) { store.clearAll() }
            }
            Spacer()
            Text(store.mode == .global ? "当前：全局" : "当前：指定应用")
                .font(.system(size: 11))
                .foregroundColor(Theme.textFaint)
        }
    }

    private func actionButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 11, weight: .bold))
                Text(title).font(.system(size: 12, weight: .semibold))
            }
            .foregroundColor(Theme.textDim)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(Color.white.opacity(0.05)))
            .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var listCard: some View {
        GlassCard(padding: 0) {
            VStack(spacing: 0) {
                ForEach(Array(AppCatalog.all.indices), id: \.self) { index in
                    let app = AppCatalog.all[index]
                    AppRow(app: app, on: store.isOn(app)) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            store.toggle(app)
                        }
                    }
                    if index < AppCatalog.all.count - 1 {
                        Rectangle()
                            .fill(Theme.stroke)
                            .frame(height: 1)
                            .padding(.leading, 70)
                    }
                }
            }
        }
    }

    private var hintCard: some View {
        GlassCard(padding: 16) {
            HStack(alignment: .top, spacing: 11) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(Theme.accentAlt)
                VStack(alignment: .leading, spacing: 5) {
                    Text("两件事分开看")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Text("生效模式为「全局」时，所有应用都用这份坐标，本页勾选只作预设保存；切成「指定应用」后，只有打勾的应用生效。")
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

struct AppRow: View {
    let app: TargetApp
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                AppGlyph(app: app)

                VStack(alignment: .leading, spacing: 3) {
                    Text(app.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Text("\(app.role) · \(app.id)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundColor(Theme.textFaint)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer(minLength: 8)
                CheckMark(on: on)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct AppGlyph: View {
    let app: TargetApp

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(colors: [Color(hex: app.tint).opacity(0.95),
                                            Color(hex: app.tint).opacity(0.62)],
                                   startPoint: .top,
                                   endPoint: .bottom)
                )
                .frame(width: 42, height: 42)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.white.opacity(0.14), lineWidth: 1)
                )
            Text(app.glyph)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Color(hex: 0x0A0D12))
        }
    }
}

struct CheckMark: View {
    let on: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(on ? AnyShapeStyle(Theme.accentGradient)
                          : AnyShapeStyle(Color.white.opacity(0.04)))
                .frame(width: 24, height: 24)
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(on ? Color.clear : Theme.strokeStrong, lineWidth: 1.2)
                .frame(width: 24, height: 24)
            if on {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundColor(Theme.bg)
            }
        }
    }
}
