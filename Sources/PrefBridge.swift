import Foundation

/// 配置落盘：写进注入端可直读的偏好域 `local.jibo.location`，
/// 写完发一条 Darwin 通知，注入端收到后热重载，不用注销。
enum PrefBridge {
    static let domain     = "local.jibo.location"
    static let plistPath  = "/var/mobile/Library/Preferences/local.jibo.location.plist"
    static let notifyName = "local.jibo.location.changed"

    enum Key {
        static let power = "Enabled"      // Bool  总开关
        static let mode  = "Mode"         // Int   0 全局 / 1 指定应用
        static let lat   = "Latitude"     // Double
        static let lng   = "Longitude"    // Double
        static let place = "PlaceName"    // String
        static let apps  = "ScopedApps"   // [String] bundle id
    }

    struct Snapshot {
        var power: Bool = false
        var mode: Int = 0
        var lat: Double = 39.908722
        var lng: Double = 116.397499
        var place: String = "北京市 · 天安门"
        var apps: [String] = []
    }

    // MARK: - 写

    static func setBool(_ value: Bool, key: String)     { store(value, key: key) }
    static func setInt(_ value: Int, key: String)       { store(value, key: key) }
    static func setDouble(_ value: Double, key: String) { store(value, key: key) }
    static func setString(_ value: String, key: String) { store(value, key: key) }
    static func setArray(_ value: [String], key: String) { store(value, key: key) }

    private static func store(_ value: Any, key: String) {
        CFPreferencesSetAppValue(key as CFString, value as CFTypeRef, domain as CFString)
        CFPreferencesAppSynchronize(domain as CFString)

        UserDefaults.standard.set(value, forKey: key)

        // 冗余落一份到全局偏好路径：注入端（tweak）按这个文件读，绕开 cfprefsd 的容器重定向
        writePlistFallback(key: key, value: value)
        post()
    }

    /// 自检：全局 plist 里能不能读到这份坐标（注入端读的就是它）
    static func verify(lat: Double, lng: Double) -> Bool {
        let url = URL(fileURLWithPath: plistPath)
        guard let dict = NSDictionary(contentsOf: url) as? [String: Any],
              let savedLat = dict[Key.lat] as? Double,
              let savedLng = dict[Key.lng] as? Double else { return false }
        return abs(savedLat - lat) < 1e-6 && abs(savedLng - lng) < 1e-6
    }

    /// 无沙盒权限时的兜底：直接落 plist 文件
    private static func writePlistFallback(key: String, value: Any) {
        let url = URL(fileURLWithPath: plistPath)
        var dict = (NSDictionary(contentsOf: url) as? [String: Any]) ?? [:]
        dict[key] = value
        guard let data = try? PropertyListSerialization.data(fromPropertyList: dict,
                                                             format: .xml,
                                                             options: 0) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private static func post() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(notifyName as CFString),
            nil, nil, true
        )
    }

    // MARK: - 读

    private static func read(_ key: String) -> Any? {
        if let value: AnyObject = CFPreferencesCopyAppValue(key as CFString, domain as CFString) {
            return value
        }
        return UserDefaults.standard.object(forKey: key)
    }

    static func snapshot() -> Snapshot {
        var s = Snapshot()
        if let v = read(Key.power) as? Bool      { s.power = v }
        if let v = read(Key.mode) as? Int        { s.mode = v }
        if let v = read(Key.lat) as? Double      { s.lat = v }
        if let v = read(Key.lng) as? Double      { s.lng = v }
        if let v = read(Key.place) as? String    { s.place = v }
        if let v = read(Key.apps) as? [String]   { s.apps = v }
        return s
    }

    // MARK: - 定位记录（只存本机）

    private static let recordsKey = "JiboLocation.Records"

    static func loadRecords() -> [RecordEntry] {
        guard let data = UserDefaults.standard.data(forKey: recordsKey),
              let list = try? JSONDecoder().decode([RecordEntry].self, from: data) else {
            return []
        }
        return list
    }

    static func saveRecords(_ list: [RecordEntry]) {
        guard let data = try? JSONEncoder().encode(list) else { return }
        UserDefaults.standard.set(data, forKey: recordsKey)
    }
}
