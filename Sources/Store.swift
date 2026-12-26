import Foundation
import Combine
import CoreLocation

final class Store: ObservableObject {
    @Published var power: Bool {
        didSet { PrefBridge.setBool(power, key: PrefBridge.Key.power) }
    }

    @Published var mode: EffectMode {
        didSet { PrefBridge.setInt(mode.rawValue, key: PrefBridge.Key.mode) }
    }

    @Published var latitude: Double
    @Published var longitude: Double

    @Published var placeName: String {
        didSet { PrefBridge.setString(placeName, key: PrefBridge.Key.place) }
    }

    /// 勾选的目标应用 bundle id
    @Published var enabledIDs: Set<String> {
        didSet { PrefBridge.setArray(enabledIDs.sorted(), key: PrefBridge.Key.apps) }
    }

    @Published var records: [RecordEntry] {
        didSet { PrefBridge.saveRecords(records) }
    }

    /// 常用（收藏）的 bundle id，只存本地
    @Published var favorites: Set<String> {
        didSet { UserDefaults.standard.set(Array(favorites), forKey: "JiboLocation.Favorites") }
    }

    /// 手机里扫到的真实应用
    @Published var installedApps: [InstalledApp] = []
    @Published var scanning = false
    @Published var appScanFailed = false

    @Published var toast: String?

    private var didScan = false

    init() {
        let s = PrefBridge.snapshot()
        power = s.power
        mode = EffectMode(rawValue: s.mode) ?? .global
        latitude = s.lat
        longitude = s.lng
        placeName = s.place
        enabledIDs = Set(s.apps)
        records = PrefBridge.loadRecords()
        favorites = Set(UserDefaults.standard.stringArray(forKey: "JiboLocation.Favorites") ?? [])
    }

    // MARK: - 派生状态

    var userApps: [InstalledApp] { installedApps.filter { !$0.isSystem } }
    var systemApps: [InstalledApp] { installedApps.filter { $0.isSystem } }

    var enabledCount: Int {
        if installedApps.isEmpty { return enabledIDs.count }
        let known = Set(installedApps.map { $0.id })
        return enabledIDs.intersection(known).count
    }

    var scopeText: String {
        mode == .global ? "全局生效" : (enabledCount == 0 ? "尚未选择应用" : "指定 \(enabledCount) 个应用")
    }

    var activeText: String {
        guard power else { return "未启用" }
        if mode == .selected && enabledCount == 0 { return "待选择应用" }
        return "已生效"
    }

    var active: Bool {
        power && !(mode == .selected && enabledCount == 0)
    }

    var coordText: String {
        String(format: "%.6f, %.6f", latitude, longitude)
    }

    func name(of bundleID: String) -> String {
        installedApps.first { $0.id == bundleID }?.name ?? bundleID
    }

    // MARK: - 应用扫描

    func scanAppsIfNeeded() {
        guard !didScan else { return }
        didScan = true
        rescanApps()
    }

    func rescanApps() {
        guard !scanning else { return }
        scanning = true
        DispatchQueue.global(qos: .userInitiated).async {
            let list = AppScanner.scan()
            DispatchQueue.main.async {
                self.installedApps = list
                self.scanning = false
                self.appScanFailed = list.isEmpty
            }
        }
    }

    // MARK: - 勾选

    func isOn(_ bundleID: String) -> Bool { enabledIDs.contains(bundleID) }

    func toggle(_ bundleID: String) {
        if enabledIDs.contains(bundleID) {
            enabledIDs.remove(bundleID)
        } else {
            enabledIDs.insert(bundleID)
        }
    }

    // MARK: - 收藏（常用应用）

    func isFavorite(_ bundleID: String) -> Bool { favorites.contains(bundleID) }

    func toggleFavorite(_ bundleID: String) {
        if favorites.contains(bundleID) {
            favorites.remove(bundleID)
            showToast("已取消收藏")
        } else {
            favorites.insert(bundleID)
            showToast("已收藏")
        }
    }

    func selectAll(_ apps: [InstalledApp]) {
        enabledIDs.formUnion(apps.map { $0.id })
    }

    func clearAll() { enabledIDs.removeAll() }

    // MARK: - 落点

    /// 落点确认：写坐标 + 写地点名 + 记一条历史
    func apply(lat: Double, lng: Double, name: String? = nil) {
        guard abs(lat) <= 90, abs(lng) <= 180, !(lat == 0 && lng == 0) else {
            showToast("坐标超出范围")
            return
        }
        latitude = lat
        longitude = lng
        PrefBridge.setDouble(lat, key: PrefBridge.Key.lat)
        PrefBridge.setDouble(lng, key: PrefBridge.Key.lng)

        var finalName = placeName
        if let n = name, !n.trimmingCharacters(in: .whitespaces).isEmpty {
            finalName = n.trimmingCharacters(in: .whitespaces)
            placeName = finalName
        }

        insertRecord(name: finalName, lat: lat, lng: lng)
        showToast("已落点 \(String(format: "%.4f, %.4f", lat, lng))")
    }

    /// 只收藏这个点，不改当前生效坐标
    func favorite(lat: Double, lng: Double, name: String? = nil) {
        guard abs(lat) <= 90, abs(lng) <= 180, !(lat == 0 && lng == 0) else {
            showToast("坐标超出范围")
            return
        }
        if isFavorited(lat: lat, lng: lng) {
            showToast("这个点已经在收藏里了")
            return
        }
        let title = (name?.isEmpty == false ? name! : (placeName.isEmpty ? "未命名地点" : placeName))
        insertRecord(name: title, lat: lat, lng: lng)
        showToast("已收藏到定位记录")
    }

    func isFavorited(lat: Double, lng: Double) -> Bool {
        records.contains { abs($0.lat - lat) < 1e-6 && abs($0.lng - lng) < 1e-6 }
    }

    private func insertRecord(name: String, lat: Double, lng: Double) {
        let entry = RecordEntry(name: name, lat: lat, lng: lng, ts: Date())
        records.insert(entry, at: 0)
        if records.count > 30 { records.removeLast(records.count - 30) }
    }

    func deleteRecord(_ entry: RecordEntry) {
        records.removeAll { $0.id == entry.id }
    }

    func clearRecords() {
        records.removeAll()
        showToast("记录已清空")
    }

    func showToast(_ text: String) {
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            guard let self = self, self.toast == text else { return }
            self.toast = nil
        }
    }
}

/// 只用来给「定位」按钮取一次真实坐标
final class Locator: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var coordinate: CLLocationCoordinate2D?
    @Published var denied = false

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func request() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        default:
            denied = true
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            denied = true
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        coordinate = c
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
