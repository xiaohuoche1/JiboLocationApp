import Foundation
import Combine
import CoreLocation

final class Store: ObservableObject {
    @Published var power: Bool {
        didSet {
            PrefBridge.setBool(power, key: PrefBridge.Key.power)
            syncLocationSimulation()
        }
    }

    @Published var mode: EffectMode {
        didSet {
            PrefBridge.setInt(mode.rawValue, key: PrefBridge.Key.mode)
            syncLocationSimulation()
        }
    }

    @Published var latitude: Double
    @Published var longitude: Double

    @Published var placeName: String {
        didSet { PrefBridge.setString(placeName, key: PrefBridge.Key.place) }
    }

    /// 勾选的目标应用 bundle id
    @Published var enabledIDs: Set<String> {
        didSet {
            PrefBridge.setArray(enabledIDs.sorted(), key: PrefBridge.Key.apps)
            syncLocationSimulation()
        }
    }

    @Published var records: [RecordEntry] {
        didSet { PrefBridge.saveRecords(records) }
    }

    /// 常用（收藏）的 bundle id，只存本地
    @Published var favorites: Set<String> {
        didSet { UserDefaults.standard.set(Array(favorites), forKey: "JiboLocation.Favorites") }
    }

    /// 底图是否强制用高德栅格（默认走苹果地图）
    @Published var mapTiles: Bool {
        didSet { UserDefaults.standard.set(mapTiles, forKey: "JiboLocation.UseTiles") }
    }

    /// 国内坐标系校正：系统定位是 WGS-84，高德瓦片是 GCJ-02，默认开启
    @Published var chinaShift: Bool {
        didSet {
            UserDefaults.standard.set(chinaShift, forKey: "JiboLocation.ChinaShift")
            syncLocationSimulation(force: true)
        }
    }

    /// 手机里扫到的真实应用
    @Published var installedApps: [InstalledApp] = []
    @Published var scanning = false
    @Published var appScanFailed = false

    @Published var toast: String?

    /// 系统级定位模拟是否已经接管成功
    @Published var simActive = false

    private var didScan = false
    private var simSignature = ""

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
        mapTiles = UserDefaults.standard.bool(forKey: "JiboLocation.UseTiles")
        if UserDefaults.standard.object(forKey: "JiboLocation.ChinaShift") == nil {
            chinaShift = true
        } else {
            chinaShift = UserDefaults.standard.bool(forKey: "JiboLocation.ChinaShift")
        }
        if active { syncLocationSimulation(force: true) }
    }

    // MARK: - 系统定位模拟

    /// 把「开关 + 坐标」推给 locationd：active 时接管，否则停掉
    /// 指定应用模式只能靠注入生效；本机不再推全局模拟，免得「选了应用却全机生效」
    var canSimulateGlobally: Bool {
        active && mode == .global
    }

    func syncLocationSimulation(force: Bool = false) {
        let signature = active ? String(format: "%d|%.7f|%.7f|%d", 1, latitude, longitude, chinaShift ? 1 : 0) : "off"
        if !force && signature == simSignature { return }
        simSignature = signature

        if !canSimulateGlobally {
            JiboLocSimStop()
            simActive = false
            return
        }

        if active {
            // 系统模拟走 WGS-84，落点是高德瓦片上的 GCJ-02，这里换回去
            let target = chinaShift ? ChinaCoord.wgs(CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
                                    : CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            let ok = JiboLocSimStart(target.latitude, target.longitude)
            simActive = ok
        } else {
            JiboLocSimStop()
            simActive = false
        }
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
        if mode == .selected {
            return enabledCount == 0 ? "待选择应用" : "待注入生效"
        }
        return simActive ? "已生效" : "已开启"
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
        syncLocationSimulation(force: true)
        // 半秒后再补推一次，让系统与其它 App 在两秒内就切到新位置
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.syncLocationSimulation(force: true)
        }
        if canSimulateGlobally {
            showToast(simActive ? "已接管系统定位" : "坐标已存，系统模拟接口不可用")
        } else if power && mode == .selected {
            showToast("已保存：指定应用需注入包才生效")
        } else {
            showToast("坐标已存，总开关没开")
        }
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

    /// 取真实位置前先暂停模拟，不然本 App 拿到的也是假坐标
    private var simSuspended = false

    func suspendSimulationForRealFix() {
        guard simActive else { return }
        JiboLocSimStop()
        simActive = false
        simSuspended = true
    }

    func resumeSimulationIfNeeded() {
        guard simSuspended else { return }
        simSuspended = false
        syncLocationSimulation(force: true)
    }

    // MARK: - 长按取点：顺手把地址反解出来，记录里才不会全是同一个旧地址

    private let geocoder = CLGeocoder()

    func applyWithAddress(lat: Double, lng: Double) {
        apply(lat: lat, lng: lng, name: "")
        let target = chinaShift ? ChinaCoord.wgs(CLLocationCoordinate2D(latitude: lat, longitude: lng))
                                : CLLocationCoordinate2D(latitude: lat, longitude: lng)
        let location = CLLocation(latitude: target.latitude, longitude: target.longitude)
        geocoder.cancelGeocode()
        geocoder.reverseGeocodeLocation(location) { [weak self] marks, _ in
            guard let self = self, let mark = marks?.first else { return }
            var parts: [String] = []
            if let name = mark.name, !name.isEmpty { parts.append(name) }
            if let sub = mark.subLocality, !sub.isEmpty, !parts.contains(sub) { parts.append(sub) }
            if let street = mark.thoroughfare, !street.isEmpty, !parts.contains(street) { parts.append(street) }
            let address = parts.joined(separator: " ")
            guard !address.isEmpty else { return }
            DispatchQueue.main.async {
                if let idx = self.records.firstIndex(where: {
                    abs($0.lat - lat) < 1e-5 && abs($0.lng - lng) < 1e-5
                }) {
                    self.records[idx].name = address
                    self.persistRecordsPublic()
                }
                // 只有地图还停在这份坐标上时才回填地点名
                if abs(self.latitude - lat) < 1e-5 && abs(self.longitude - lng) < 1e-5 {
                    self.placeName = address
                }
            }
        }
    }

    /// 点记录：不同坐标→切换过去；同一个坐标且已开启→关掉
    func toggleRecord(_ entry: RecordEntry) {
        let same = abs(entry.lat - latitude) < 1e-7 && abs(entry.lng - longitude) < 1e-7
        if same && power {
            power = false
            syncLocationSimulation(force: true)
            showToast("已关闭定位")
        } else {
            if !power { power = true }     // 点一下就开启，不用再按保存
            apply(lat: entry.lat, lng: entry.lng, name: entry.name)
        }
    }

    /// 自动存记录：同一坐标（1e-5 内）不重复堆叠，直接刷新到最前
    func persistRecordsPublic() { persistRecords() }

    private func insertRecord(name: String, lat: Double, lng: Double) {
        if let idx = records.firstIndex(where: {
            abs($0.lat - lat) < 1e-5 && abs($0.lng - lng) < 1e-5
        }) {
            var hit = records[idx]
            records.remove(at: idx)
            hit.ts = Date()
            if !name.isEmpty { hit.name = name }
            records.insert(hit, at: 0)
            persistRecords()
            return
        }

        let entry = RecordEntry(name: name, lat: lat, lng: lng, ts: Date())
        records.insert(entry, at: 0)
        if records.count > 30 { records.removeLast(records.count - 30) }
        persistRecords()
    }

    private func persistRecords() {
        PrefBridge.saveRecords(records)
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
    @Published var accuracy: Double?
    @Published var denied = false
    @Published var busy = false

    /// 取到的原始定位是 WGS-84，转成 GCJ-02 才能对得上高德瓦片
    var shiftToGCJ = true
    private let manager = CLLocationManager()
    private var best: CLLocation?
    private var samples: [CLLocation] = []
    private var startedAt = Date()
    private var settleTimer: Timer?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
    }

    func request() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            if #available(iOS 14.0, *) {
                manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey: "PreciseLocation")
            }
            begin()
        default:
            denied = true
        }
    }

    /// 连采几秒，取最准的一条，避免一上来拿到的是缓存粗点
    private func begin() {
        best = nil
        samples.removeAll()
        startedAt = Date()
        busy = true
        manager.startUpdatingLocation()
        settleTimer?.invalidate()
        settleTimer = Timer.scheduledTimer(withTimeInterval: 3.2, repeats: false) { [weak self] _ in
            self?.finish()
        }
    }

    private func finish() {
        settleTimer?.invalidate()
        settleTimer = nil
        manager.stopUpdatingLocation()
        busy = false
        // 多次采样按精度加权平均，抖动明显比单点小
        guard let anchor = best else { return }
        let limit = max(12.0, anchor.horizontalAccuracy * 1.8)
        let pool = samples.filter {
            $0.horizontalAccuracy > 0
                && $0.horizontalAccuracy <= limit
                && $0.distance(from: anchor) <= 18
        }
        var lat = anchor.coordinate.latitude
        var lng = anchor.coordinate.longitude
        if pool.count >= 2 {
            var sumLat = 0.0, sumLng = 0.0, sumW = 0.0
            for s in pool {
                let acc = max(3.0, s.horizontalAccuracy)
                let w = 1.0 / (acc * acc)
                sumLat += s.coordinate.latitude * w
                sumLng += s.coordinate.longitude * w
                sumW += w
            }
            if sumW > 0 {
                lat = sumLat / sumW
                lng = sumLng / sumW
            }
        }
        let merged = CLLocationCoordinate2D(latitude: lat, longitude: lng)
        coordinate = shiftToGCJ ? ChinaCoord.gcj(merged) : merged
        accuracy = min(anchor.horizontalAccuracy,
                       pool.map { $0.horizontalAccuracy }.min() ?? anchor.horizontalAccuracy)
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            begin()
        case .denied, .restricted:
            denied = true
            busy = false
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let now = Date()
        // 第一条可用点先甩出去，地图立刻过去，精修在后面继续
        if coordinate == nil, let first = locations.last(where: { now.timeIntervalSince($0.timestamp) < 12 && $0.horizontalAccuracy > 0 && $0.horizontalAccuracy < 200 }) {
            coordinate = shiftToGCJ ? ChinaCoord.gcj(first.coordinate) : first.coordinate
            accuracy = first.horizontalAccuracy
        }
        for location in locations {
            let fresh = now.timeIntervalSince(location.timestamp) < 12
            let usable = location.horizontalAccuracy > 0 && location.horizontalAccuracy < 60
            guard fresh, usable else { continue }
            samples.append(location)
            if best == nil || location.horizontalAccuracy < (best?.horizontalAccuracy ?? .greatestFiniteMagnitude) {
                best = location
            }
        }

        // 够准就马上收：12m 内直接结束，采了一会儿 35m 内也不再等
        if let b = best {
            if b.horizontalAccuracy <= 8 { finish(); return }
            if now.timeIntervalSince(startedAt) > 1.2 && b.horizontalAccuracy <= 25 { finish(); return }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if (error as NSError).code == CLError.denied.rawValue {
            denied = true
        }
        finish()
    }
}
