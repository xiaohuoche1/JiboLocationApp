import SwiftUI
import MapKit

struct LocateView: View {
    @EnvironmentObject private var store: Store
    @StateObject private var locator = Locator()

    @State private var region = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 39.908722, longitude: 116.397499),
        span: MKCoordinateSpan(latitudeDelta: 0.010, longitudeDelta: 0.010))

    @State private var loaded = false
    @State private var showInfo = false
    @State private var showEditor = false
    @State private var editLat = ""
    @State private var editLng = ""
    @State private var editName = ""

    private var favorited: Bool {
        store.isFavorited(lat: region.center.latitude, lng: region.center.longitude)
    }

    private var centerText: String {
        String(format: "%.6f, %.6f", region.center.latitude, region.center.longitude)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Map(coordinateRegion: $region,
                interactionModes: [.pan, .zoom],
                showsUserLocation: false)
                .ignoresSafeArea()

            marker

            VStack(spacing: 0) {
                topBar
                Spacer(minLength: 0)
            }

            sideButtons

            bottomPanel
                .padding(.horizontal, 12)
                .padding(.bottom, 74)
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            center(on: CLLocationCoordinate2D(latitude: store.latitude, longitude: store.longitude))
        }
        .onChange(of: store.coordText) { _ in
            center(on: CLLocationCoordinate2D(latitude: store.latitude, longitude: store.longitude))
        }
        .onChange(of: locator.coordinate?.latitude ?? 0) { value in
            guard value != 0, let c = locator.coordinate else { return }
            withAnimation(.easeInOut(duration: 0.45)) { center(on: c) }
        }
        .alert(isPresented: $showInfo) {
            Alert(title: Text("虚拟定位"),
                  message: Text("拖动地图把十字准星对准目标位置，点「保存并应用」写入配置。\n\n当前生效：\(store.mode.title) · \(store.scopeText)\n配置域：local.jibo.location"),
                  dismissButton: .default(Text("知道了")))
        }
        .sheet(isPresented: $showEditor) { editor }
    }

    // MARK: - 顶部

    private var topBar: some View {
        HStack(spacing: 12) {
            RoundIconButton(icon: "arrow.counterclockwise", size: 38) {
                center(on: CLLocationCoordinate2D(latitude: store.latitude, longitude: store.longitude))
                store.showToast("已回到落点")
            }

            Spacer(minLength: 0)

            HStack(spacing: 6) {
                Circle()
                    .fill(store.active ? Theme.accent : Theme.textFaint)
                    .frame(width: 6, height: 6)
                Text(store.active ? "虚拟定位中" : "未启用")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.text)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Capsule().fill(Color.white))
            .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
            .shadow(color: Theme.cardShadow, radius: 12, x: 0, y: 5)

            Spacer(minLength: 0)

            RoundIconButton(icon: "info", size: 38) { showInfo = true }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }

    // MARK: - 中心落点

    private var marker: some View {
        VStack(spacing: 7) {
            ZStack {
                Circle().fill(Color.white)
                    .frame(width: 30, height: 30)
                    .shadow(color: Color.black.opacity(0.20), radius: 7, x: 0, y: 3)
                Circle().fill(Theme.accent).frame(width: 18, height: 18)
                Circle().fill(Color.white.opacity(0.95)).frame(width: 6, height: 6)
            }

            Text(centerText)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(Theme.text)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.95)))
                .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
                .shadow(color: Theme.cardShadow, radius: 8, x: 0, y: 3)
        }
        .offset(y: -34)
        .allowsHitTesting(false)
    }

    // MARK: - 右侧按钮

    private var sideButtons: some View {
        VStack(spacing: 10) {
            RoundIconButton(icon: favorited ? "star.fill" : "star",
                            size: 44,
                            tint: favorited ? Theme.accent : Theme.textDim) {
                store.favorite(lat: region.center.latitude,
                               lng: region.center.longitude,
                               name: store.placeName)
            }
            RoundIconButton(icon: "location.fill", size: 44, tint: .white, background: Theme.accent) {
                locator.request()
                if locator.denied { store.showToast("未获得定位权限，请在系统设置里打开") }
            }
            RoundIconButton(icon: "scope", size: 44) {
                center(on: CLLocationCoordinate2D(latitude: store.latitude, longitude: store.longitude))
                store.showToast("已对准落点")
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, 14)
        .padding(.bottom, 374)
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
                        Text(centerText)
                            .font(.system(size: 16, weight: .semibold, design: .monospaced))
                            .foregroundColor(Theme.text)
                    }
                    Spacer()
                    Button {
                        editLat = String(format: "%.6f", region.center.latitude)
                        editLng = String(format: "%.6f", region.center.longitude)
                        editName = store.placeName
                        showEditor = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "keyboard")
                            Text("手动输入")
                        }
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(Theme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Theme.accent.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                }

                Rectangle().fill(Theme.stroke).frame(height: 1)

                HStack(spacing: 8) {
                    Image(systemName: "mappin.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.accent)
                    TextField("地点名称", text: $store.placeName)
                        .font(.system(size: 14))
                        .foregroundColor(Theme.text)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                    Spacer(minLength: 6)
                    Toggle("", isOn: $store.power)
                        .labelsHidden()
                        .tint(Theme.accent)
                }

                Button {
                    store.apply(lat: region.center.latitude,
                                lng: region.center.longitude,
                                name: store.placeName)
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

    // MARK: - 手动输入

    private var editor: some View {
        NavigationView {
            VStack(spacing: 14) {
                InputField(title: "纬度", text: $editLat, placeholder: "39.908722")
                InputField(title: "经度", text: $editLng, placeholder: "116.397499")
                InputField(title: "地点名称", text: $editName, placeholder: "如：朔城区 · 张辽路")
                Spacer()
            }
            .padding(20)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("手动输入坐标")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showEditor = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确定") {
                        let lat = Double(editLat.trimmingCharacters(in: .whitespaces)) ?? 0
                        let lng = Double(editLng.trimmingCharacters(in: .whitespaces)) ?? 0
                        guard abs(lat) <= 90, abs(lng) <= 180, !(lat == 0 && lng == 0) else {
                            store.showToast("坐标格式不正确")
                            return
                        }
                        showEditor = false
                        withAnimation(.easeInOut(duration: 0.35)) {
                            center(on: CLLocationCoordinate2D(latitude: lat, longitude: lng))
                        }
                        store.apply(lat: lat, lng: lng, name: editName)
                    }
                }
            }
        }
    }

    private func center(on coord: CLLocationCoordinate2D) {
        region = MKCoordinateRegion(center: coord, span: region.span)
    }
}

struct InputField: View {
    let title: String
    @Binding var text: String
    var placeholder: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11))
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
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.field)
                )
        }
    }
}
