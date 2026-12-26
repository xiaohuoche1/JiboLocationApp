import SwiftUI
import CoreLocation

struct LocateView: View {
    @EnvironmentObject private var store: Store
    @StateObject private var locator = Locator()
    @StateObject private var heading = HeadingReader()

    @State private var center = CLLocationCoordinate2D(latitude: 39.908722, longitude: 116.397499)
    @State private var token = 0
    @State private var loaded = false
    @State private var showInfo = false
    @State private var showSearch = false
    @State private var pulse = false
    @State private var zoomDelta = 0

    private var coordText: String {
        String(format: "%.6f, %.6f", center.latitude, center.longitude)
    }

    private var statusText: String {
        if store.simActive { return "虚拟定位中" }
        if store.active { return "模拟未生效" }
        return "未启用"
    }

    private var statusColor: Color {
        if store.simActive { return Theme.accent }
        if store.active { return Theme.warn }
        return Theme.textFaint
    }

    private var favorited: Bool {
        store.isFavorited(lat: center.latitude, lng: center.longitude)
    }

    var body: some View {
        ZStack {
            AMapView(focus: center,
                     focusToken: token,
                     zoomDelta: zoomDelta,
                     onCenterChange: { c in
                         center = c
                     },
                     onLongPress: { c in
                         center = c
                         token += 1
                         // 长按即定位生效，不再让用户确认
                         if !store.power { store.power = true }
                         store.apply(lat: c.latitude, lng: c.longitude, name: "")
                         store.showToast("已定位到长按位置")
                     },
                     onLoadState: { _ in })
                .ignoresSafeArea()

            VStack(spacing: 0) {
                Rectangle().fill(Theme.topScrim).frame(height: 150)
                Spacer(minLength: 0)
                Rectangle().fill(Theme.bottomScrim).frame(height: 210)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            marker

            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 0)
            }

            // 左下：放大 / 缩小
            VStack {
                Spacer(minLength: 0)
                HStack {
                    zoomPad
                    Spacer(minLength: 0)
                }
                .padding(.leading, 14)
                .padding(.bottom, 226)
            }

            // 右上角：收藏 + 对准落点
            VStack {
                HStack {
                    Spacer()
                    topButtons
                }
                .padding(.trailing, 14)
                .padding(.top, 136)
                Spacer(minLength: 0)
            }

            // 右下角：搜索 + 当前定位
            VStack {
                Spacer(minLength: 0)
                HStack {
                    Spacer()
                    bottomButtons
                }
                .padding(.trailing, 14)
                .padding(.bottom, 226)
            }

        }
        .overlay(alignment: .bottom) {
            bottomPanel
                .padding(.horizontal, 12)
                .padding(.bottom, 74)
        }
        .onAppear {
            heading.start()
            guard !loaded else { return }
            loaded = true
            focus(on: CLLocationCoordinate2D(latitude: store.latitude, longitude: store.longitude),
                  animated: false)
        }
        .onDisappear { heading.stop() }
        .onChange(of: store.coordText) { _ in
            let target = CLLocationCoordinate2D(latitude: store.latitude, longitude: store.longitude)
            guard abs(target.latitude - center.latitude) > 1e-6
                    || abs(target.longitude - center.longitude) > 1e-6 else { return }
            focus(on: target, animated: true)
        }
        .onChange(of: locator.coordinate?.latitude ?? 0) { value in
            guard value != 0, let c = locator.coordinate else { return }
            focus(on: c, animated: true)
        }
        .alert(isPresented: $showInfo) {
            Alert(title: Text("怎么用"),
                  message: Text("· 左上角飞机：亮=已开启定位接管，灭=已关闭，点一下切换\n· 右上角指南针：显示手机朝向（红针指北）\n· 拖动地图，中间蓝点就是落点；长按地图直接定位到手指处\n· 右下角：放大镜搜地名（点结果即落点）、箭头回到当前定位\n· 右上星标收藏、准星回到已保存落点\n\n当前：\(store.mode.title) · \(store.scopeText)\n配置域：local.jibo.location"),
                  dismissButton: .default(Text("知道了")))
        }
        .sheet(isPresented: $showSearch) {
            AddressSearchView(around: center) { coordinate, name in
                focus(on: coordinate, animated: true)
                if !name.isEmpty { store.placeName = name }
                // 点一下就直接定位并接管，不再让用户按「保存并应用」
                if !store.power { store.power = true }
                store.apply(lat: coordinate.latitude, lng: coordinate.longitude, name: name)
                store.showToast("已定位到 \(name)")
            }
        }
    }

    // MARK: - 顶部

    private var topBar: some View {
        HStack(spacing: 10) {
            RoundIconButton(icon: "airplane",
                            size: 42,
                            tint: store.power ? .white : Theme.textDim,
                            background: store.power ? Theme.accent : .white) {
                withAnimation(.easeInOut(duration: 0.18)) { store.power.toggle() }
                store.syncLocationSimulation(force: true)
                if store.power {
                    store.showToast(store.simActive ? "定位已开启" : "定位已开启（模拟未生效）")
                } else {
                    store.showToast("定位已关闭")
                }
            }

            RoundIconButton(icon: "info", size: 34, tint: Theme.textDim) { showInfo = true }

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 6, height: 6)
                Text(statusText)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.text)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Capsule().fill(Color.white))
            .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
            .shadow(color: Theme.cardShadow, radius: 12, x: 0, y: 5)

            Spacer(minLength: 0)

            CompassBadge(heading: heading)
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }

    // MARK: - 中心落点

    private var marker: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(Theme.accent.opacity(0.16))
                    .frame(width: 34, height: 34)
                    .scaleEffect(pulse ? 2.1 : 1)
                    .opacity(pulse ? 0 : 0.9)

                Circle()
                    .fill(Color.white)
                    .frame(width: 34, height: 34)
                    .shadow(color: Color(hex: 0x0B2A4A, alpha: 0.26), radius: 9, x: 0, y: 4)

                Circle()
                    .fill(Theme.accentGradient)
                    .frame(width: 21, height: 21)

                Circle()
                    .fill(Color.white)
                    .frame(width: 6, height: 6)
            }
            .frame(width: 72, height: 72)

            HStack(spacing: 6) {
                Text("纬")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(Theme.accent)
                Text(String(format: "%.6f", center.latitude))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(Theme.text)
                Text("经")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(Theme.accent)
                Text(String(format: "%.6f", center.longitude))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(Theme.text)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(.ultraThinMaterial)
            )
            .overlay(Capsule().fill(Color.white.opacity(0.7)))
            .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
            .clipShape(Capsule())
            .shadow(color: Theme.cardShadow, radius: 10, x: 0, y: 4)
        }
        .offset(y: -14)
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeOut(duration: 2.0).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
    }

    // MARK: - 右侧按钮

    private var zoomPad: some View {
        VStack(spacing: 0) {
            Button {
                zoomDelta += 1
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Theme.textDim)
                    .frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)

            Rectangle().fill(Theme.stroke).frame(width: 22, height: 1)

            Button {
                zoomDelta -= 1
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Theme.textDim)
                    .frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.ultraThinMaterial)
        )
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.82))
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
        .shadow(color: Theme.cardShadow, radius: 12, x: 0, y: 5)
    }

    private var topButtons: some View {
        VStack(spacing: 10) {
            RoundIconButton(icon: favorited ? "star.fill" : "star",
                            size: 44,
                            tint: favorited ? Theme.warn : Theme.textDim) {
                store.favorite(lat: center.latitude, lng: center.longitude, name: store.placeName)
            }
            RoundIconButton(icon: "scope", size: 44) {
                focus(on: CLLocationCoordinate2D(latitude: store.latitude, longitude: store.longitude),
                      animated: true)
                store.showToast("已对准落点")
            }
        }
    }

    private var bottomButtons: some View {
        VStack(spacing: 10) {
            RoundIconButton(icon: "magnifyingglass", size: 44) {
                showSearch = true
            }
            RoundIconButton(icon: "location.fill", size: 44, tint: .white, background: Theme.accent) {
                locator.request()
                if locator.denied { store.showToast("未获得定位权限，请在系统设置里打开") }
            }
        }
    }

    // MARK: - 底部面板

    private var bottomPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("落点坐标")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(Theme.textFaint)
                        .tracking(0.6)
                    Text(String(format: "%.6f, %.6f", center.latitude, center.longitude))
                        .font(.system(size: 17, weight: .semibold, design: .monospaced))
                        .foregroundColor(Theme.text)
                }
                Spacer(minLength: 0)
                Toggle("", isOn: $store.power)
                    .labelsHidden()
                    .tint(Theme.accent)
            }

            Button {
                store.apply(lat: center.latitude, lng: center.longitude, name: store.placeName)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14, weight: .bold))
                    Text("保存并应用")
                        .font(.system(size: 15, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(Theme.accentGradient)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(Color.white.opacity(0.24), lineWidth: 1)
                )
                .shadow(color: Theme.accent.opacity(0.32), radius: 12, x: 0, y: 6)
            }
            .buttonStyle(.plain)

        }
        .padding(16)
        .background(Theme.floatingFill)
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Theme.cardShadow, radius: 20, x: 0, y: 10)
    }

    // MARK: - 内部

    private func focus(on coordinate: CLLocationCoordinate2D, animated: Bool) {
        center = coordinate
        token += 1
    }
}
