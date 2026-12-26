import Foundation
import Combine

final class Store: ObservableObject {
    @Published var power: Bool {
        didSet { PrefBridge.setBool(power, key: PrefBridge.Key.power) }
    }

    @Published var mode: EffectMode {
        didSet { PrefBridge.setInt(mode.rawValue, key: PrefBridge.Key.mode) }
    }

    @Published var latitude: String
    @Published var longitude: String

    @Published var placeName: String {
        didSet { PrefBridge.setString(placeName, key: PrefBridge.Key.place) }
    }

    @Published var enabledIDs: Set<String> {
        didSet { PrefBridge.setArray(enabledIDs.sorted(), key: PrefBridge.Key.apps) }
    }

    @Published var toast: String?

    init() {
        let s = PrefBridge.snapshot()
        power = s.power
        mode = EffectMode(rawValue: s.mode) ?? .global
        latitude = s.lat
        longitude = s.lng
        placeName = s.place
        enabledIDs = Set(s.apps)
    }

    // MARK: - 派生状态

    var enabledApps: [TargetApp] {
        AppCatalog.all.filter { enabledIDs.contains($0.id) }
    }

    var enabledCount: Int { enabledApps.count }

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

    // MARK: - 操作

    func isOn(_ app: TargetApp) -> Bool { enabledIDs.contains(app.id) }

    func toggle(_ app: TargetApp) {
        if enabledIDs.contains(app.id) {
            enabledIDs.remove(app.id)
        } else {
            enabledIDs.insert(app.id)
        }
    }

    func selectAll() { enabledIDs = Set(AppCatalog.all.map { $0.id }) }

    func clearAll() { enabledIDs.removeAll() }

    func saveCoordinate() {
        let latText = latitude.trimmingCharacters(in: .whitespaces)
        let lngText = longitude.trimmingCharacters(in: .whitespaces)
        guard let lat = Double(latText), let lng = Double(lngText),
              abs(lat) <= 90, abs(lng) <= 180, !(lat == 0 && lng == 0) else {
            showToast("坐标格式不正确")
            return
        }
        latitude = String(format: "%.6f", lat)
        longitude = String(format: "%.6f", lng)
        PrefBridge.setDouble(lat, key: PrefBridge.Key.lat)
        PrefBridge.setDouble(lng, key: PrefBridge.Key.lng)
        showToast("坐标已保存")
    }

    func showToast(_ text: String) {
        toast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self = self, self.toast == text else { return }
            self.toast = nil
        }
    }
}
