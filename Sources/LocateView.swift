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
    @State private var tileFailed = false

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
                     onCenterChange: { c in center = c },
                     onLongPress: { c in
                         center = c
                         token += 1
                         store.showToast("落点已移到长按位置")
                     },
                     onLoadState: { ok in tileFailed = !ok })
                .ignoresSafeArea()

            marker

            VStack(spacing: 0) {
                topBar
                compassRow
                Spacer(minLength: 0)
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
                .padding(.bottom, 214)
            }

            if tileFailed {
                VStack {
                    Spacer()
                    Text("地图瓦片没加载出来，检查网络后再试")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Color(hex: 0x11161D, alpha: 0.82)))
                        .padding(.bottom, 224)
                }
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
        VStack(spacing: 7) {
            ZStack {
                Circle().fill(Color.white)
                    .frame(width: 32, height: 32)
                    .shadow(color: Color.black.opacity(0.22), radius: 8, x: 0, y: 3)
                Circle().fill(Theme.accent).frame(width: 19, height: 19)
                Circle().fill(Color.white.opacity(0.95)).frame(width: 6, height: 6)
            }

            Text(coordText)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(Theme.text)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.96)))
                .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
                .shadow(color: Theme.cardShadow, radius: 8, x: 0, y: 3)
        }
        .offset(y: -16)
        .allowsHitTesting(false)
    }

    // MARK: - 右侧按钮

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
        GlassCard(padding: 14, radius: 22) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("落点坐标")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(Theme.textFaint)
                        Text(coordText)
                            .font(.system(size: 16, weight: .semibold, design: .monospaced))
                            .foregroundColor(Theme.text)
                    }
                    Spacer()
                    Toggle("", isOn: $store.power)
                        .labelsHidden()
                        .tint(Theme.accent)
                }

                Button {
                    store.apply(lat: center.latitude, lng: center.longitude, name: store.placeName)
                } label: {
                    Text("保存并应用")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Theme.accentGradient)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 内部

    private func focus(on coordinate: CLLocationCoordinate2D, animated: Bool) {
        center = coordinate
        token += 1
    }
}
