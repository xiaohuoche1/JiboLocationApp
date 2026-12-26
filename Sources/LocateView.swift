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
    /// 用户自己动过地图（长按 / 缩放 / 双击），之后不让自动定位把视野拽走
    @State private var userMoved = false
    /// 「当前定位」两段式：第一下定位，第二下切跟随方向
    @State private var locateStage = false
    @State private var locateGen = 0
    @State private var zoomDelta = 0
    /// 每次「当前定位」加一，触发放大到约 3 公里视野
    @State private var fitToken = 0
    /// 每次进来先贴到当前定位（500 米视野）；「当前定位」按钮收窄到 100 米
    @State private var fitMeters: CGFloat = 50
    /// 双击地图：跟随手机朝向旋转
    @State private var followHeading = false
    /// 定位点相对屏幕中心的偏移（由地图视图实时换算，拖动/缩放时钉在地理位置上）
    @State private var markerOffset: CGSize = .zero
    /// 定位点自己的经纬度，长按时从旧点平移到新点
    @State private var markerCoord: CLLocationCoordinate2D?
    @State private var markerTask: Task<Void, Never>?

    /// 接管时定位点钉在设定的坐标上；没接管时它就是地图中心
    private var markerPoint: CLLocationCoordinate2D {
        if store.power, let c = markerCoord { return c }
        return center
    }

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

    var body: some View {
        ZStack {
            Group {
                if store.mapTiles {
                    AMapView(focus: center,
                             focusToken: token,
                             zoomDelta: zoomDelta,
                             fitMeters: fitMeters,
                             fitToken: fitToken,
                             headingDegrees: heading.degrees,
                             followHeading: followHeading,
                             onDoubleTap: {
                                 userMoved = true
                             },
                             onCenterChange: { c in
                                 center = c
                             },
                             onLongPress: { c in
                                 userMoved = true
                                 moveMarker(to: c, animated: true)
                                 if !store.power { store.power = true }
                                 store.applyWithAddress(lat: c.latitude, lng: c.longitude)
                                 store.showToast("已定位到长按位置")
                             },
                             onLoadState: { _ in },
                             marker: markerPoint,
                             onMarkerOffset: { p in pushMarker(p) })
                } else {
                    AppleMapView(focus: center,
                                 focusToken: token,
                                 zoomDelta: zoomDelta,
                                 fitMeters: fitMeters,
                                 fitToken: fitToken,
                                 headingDegrees: heading.degrees,
                                 followHeading: followHeading,
                                 onCenterChange: { c in
                                     center = c
                                 },
                                 onLongPress: { c in
                                     userMoved = true
                                     moveMarker(to: c, animated: true)
                                     if !store.power { store.power = true }
                                     store.applyWithAddress(lat: c.latitude, lng: c.longitude)
                                     store.showToast("已定位到长按位置")
                                 },
                                 onDoubleTap: {
                                     userMoved = true
                                 },
                                 onMarkerOffset: { p in pushMarker(p) },
                                 marker: markerPoint,
                                 onRenderFailed: {})
                }
            }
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
                .padding(.bottom, 108)
            }

            // 右下角：搜索 + 当前定位
            VStack {
                Spacer(minLength: 0)
                HStack {
                    Spacer()
                    bottomButtons
                }
                .padding(.trailing, 14)
                .padding(.bottom, 108)
            }

        }
        .onAppear {
            heading.start()
            guard !loaded else { return }
            loaded = true
            // 打开就贴当前定位，先给个大范围占位，取到真位置再收近
            markerCoord = CLLocationCoordinate2D(latitude: store.latitude, longitude: store.longitude)
            focus(on: CLLocationCoordinate2D(latitude: store.latitude, longitude: store.longitude),
                  animated: false)
            store.suspendSimulationForRealFix()
            locator.shiftToGCJ = store.chinaShift
            fitMeters = 500
            fitToken += 1
            locator.request()
        }
        .onDisappear { heading.stop() }
        .onChange(of: store.coordText) { _ in
            let target = CLLocationCoordinate2D(latitude: store.latitude, longitude: store.longitude)
            moveMarker(to: target, animated: true)
            guard abs(target.latitude - center.latitude) > 1e-9
                    || abs(target.longitude - center.longitude) > 1e-9 else { return }
            focus(on: target, animated: true)
        }
        .onChange(of: locator.coordinate?.latitude ?? 0) { value in
            guard value != 0, let c = locator.coordinate else { return }
            if !userMoved {
                focus(on: c, animated: true)
                fitToken += 1
            }
            if let acc = locator.accuracy {
                store.showToast(String(format: "当前定位 · 误差约 %.0f 米", acc))
            }
            store.resumeSimulationIfNeeded()
        }
        .alert(isPresented: $showInfo) {
            Alert(title: Text("怎么用"),
                  message: Text("· 左上角飞机：亮=已开启定位接管，灭=已关闭，点一下切换\n· 右上角指南针：显示手机朝向，盘面标北/东/南/西\n· 拖动地图，中间蓝点就是落点；长按地图直接定位到手指处\n· 右下角：放大镜搜地名（点结果即落点）、箭头回到当前定位\n\n当前：\(store.mode.title) · \(store.scopeText)\n配置域：local.jibo.location"),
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
            navButton("airplane", active: store.power) {
                withAnimation(.easeInOut(duration: 0.18)) { store.power.toggle() }
                store.syncLocationSimulation(force: true)
                if store.power {
                    store.showToast(store.simActive ? "定位已开启" : "定位已开启（模拟未生效）")
                } else {
                    store.showToast("定位已关闭")
                }
            }

            navButton("info", active: false) { showInfo = true }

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

    /// 左上两个按钮：同一个绘制函数，圆和图标盒子都写死，尺寸必然一致
    private func navButton(_ icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle().fill(.ultraThinMaterial)
                Circle().fill(active ? Theme.accent : Color.white.opacity(0.74))
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(active ? .white : Theme.textDim)
                    .frame(width: 20, height: 20)
            }
            .frame(width: 42, height: 42)
            .overlay(Circle().strokeBorder(Theme.glassStroke, lineWidth: 1))
            .overlay(Circle().strokeBorder(Theme.stroke, lineWidth: 0.7))
            .shadow(color: Color(hex: 0x0B2A4A, alpha: 0.14), radius: 10, x: 0, y: 4)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 中心落点

    private var marker: some View {
        VStack(spacing: 7) {
            ZStack {
                // 静态光环（不呼吸、不随缩放变化）
                Circle()
                    .stroke(Theme.accent.opacity(0.28), lineWidth: 2)
                    .frame(width: 32, height: 32)

                // 朝向箭头：跟随模式指屏幕上方，正北模式指手机实际朝向
                Triangle()
                    .fill(Theme.accent)
                    .frame(width: 9, height: 7)
                    .offset(y: -17)
                    .rotationEffect(.degrees(followHeading ? 0 : heading.degrees))
                    .opacity(heading.degrees > 0 ? 1 : 0.35)

                Circle()
                    .fill(Color.white)
                    .frame(width: 24, height: 24)
                    .shadow(color: Color(hex: 0x0B2A4A, alpha: 0.24), radius: 6, x: 0, y: 3)

                Circle()
                    .fill(Theme.accentGradient)
                    .frame(width: 15, height: 15)

                Circle()
                    .fill(Color.white)
                    .frame(width: 4.5, height: 4.5)
            }
            .frame(width: 56, height: 56)

            HStack(spacing: 5) {
                Text("纬")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(Theme.accent)
                Text(String(format: "%.6f", markerPoint.latitude))
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(Theme.text)
                Text("经")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(Theme.accent)
                Text(String(format: "%.6f", markerPoint.longitude))
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(Theme.text)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(.ultraThinMaterial)
            )
            .overlay(Capsule().fill(Color.white.opacity(0.7)))
            .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
            .clipShape(Capsule())
            .shadow(color: Theme.cardShadow, radius: 9, x: 0, y: 3)
        }
        .offset(x: markerOffset.width, y: markerOffset.height - 10)
        .allowsHitTesting(false)
    }

    // MARK: - 右侧按钮

    private var zoomPad: some View {
        VStack(spacing: 0) {
            Button {
                userMoved = true
                withAnimation(nil) { zoomDelta += 1 }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(Theme.textDim)
                    .frame(width: 46, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())

            Rectangle().fill(Theme.stroke).frame(width: 22, height: 1)

            Button {
                userMoved = true
                withAnimation(nil) { zoomDelta -= 1 }
            } label: {
                Image(systemName: "minus")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(Theme.textDim)
                    .frame(width: 46, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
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

    private var bottomButtons: some View {
        VStack(spacing: 10) {
            RoundIconButton(icon: "magnifyingglass", size: 44) {
                showSearch = true
            }
            ZStack {
                RoundIconButton(icon: followHeading ? "location.north.fill" : "location.fill",
                                size: 44,
                                tint: .white,
                                background: followHeading ? Theme.accentDeep : Theme.accent) {
                    handleLocateTap()
                }
                if locator.busy {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(0.8)
                        .allowsHitTesting(false)
                }
            }
        }
    }

    // MARK: - 底部面板

    // MARK: - 内部

    /// 点第一下：定位到当前位置 + 50 米视野；点第二下：跟随手机方向
    private func handleLocateTap() {
        if locateStage {
            locateStage = false
            followHeading.toggle()
            store.showToast(followHeading ? "已跟随手机方向，再点一次取消" : "已回到正北")
            return
        }

        locateStage = true
        locateGen += 1
        let gen = locateGen
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
            if locateGen == gen { locateStage = false }
        }

        userMoved = false
        store.suspendSimulationForRealFix()
        locator.shiftToGCJ = store.chinaShift
        fitMeters = 100
        fitToken += 1
        locator.request()
        if locator.denied { store.showToast("未获得定位权限，请在系统设置里打开") }
    }


    private func focus(on coordinate: CLLocationCoordinate2D, animated: Bool) {
        center = coordinate
        token += 1
    }

    /// 地图回调上来的偏移：小抖动直接忽略，异步写状态避免在视图更新中改 @State
    private func pushMarker(_ p: CGPoint) {
        let size = CGSize(width: p.x, height: p.y)
        if abs(size.width - markerOffset.width) < 0.5 && abs(size.height - markerOffset.height) < 0.5 {
            return
        }
        DispatchQueue.main.async {
            markerOffset = size
        }
    }

    /// 定位点从旧坐标滑到新坐标（约 0.5 秒），地图同时在平移，看上去就是「直接挪过去」
    private func moveMarker(to c: CLLocationCoordinate2D, animated: Bool) {
        markerTask?.cancel()
        guard animated, let from = markerCoord else {
            markerCoord = c
            return
        }
        if abs(c.latitude - from.latitude) < 1e-9 && abs(c.longitude - from.longitude) < 1e-9 {
            markerCoord = c
            return
        }
        markerTask = Task { @MainActor in
            let steps = 26
            for i in 1...steps {
                if Task.isCancelled { return }
                try? await Task.sleep(nanoseconds: 20_000_000)
                if Task.isCancelled { return }
                let t = Double(i) / Double(steps)
                let e = 1 - pow(1 - t, 3)
                markerCoord = CLLocationCoordinate2D(
                    latitude: from.latitude + (c.latitude - from.latitude) * e,
                    longitude: from.longitude + (c.longitude - from.longitude) * e)
            }
        }
    }
}
