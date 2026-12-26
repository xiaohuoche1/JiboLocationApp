import Foundation

/// 手机上一个真实安装的应用
struct InstalledApp: Identifiable, Hashable {
    let id: String          // bundle id
    let name: String        // 显示名
    let isSystem: Bool      // 是否系统应用
    let iconPath: String?   // 图标 png 的绝对路径（读不到就 nil，界面用占位字）

    var initial: String {
        guard let c = name.first else { return "应" }
        return String(c)
    }
}

enum EffectMode: Int, CaseIterable {
    case global = 0
    case selected = 1

    var title: String {
        switch self {
        case .global: return "全局"
        case .selected: return "指定应用"
        }
    }

    var detail: String {
        switch self {
        case .global: return "手机上所有应用都使用这一份坐标"
        case .selected: return "只有勾选的应用使用这一份坐标（需注入，未注入时按全局生效）"
        }
    }
}

/// 定位记录
struct RecordEntry: Codable, Identifiable {
    var id: String = UUID().uuidString
    var name: String
    var lat: Double
    var lng: Double
    var ts: Date

    var coordText: String {
        String(format: "%.6f, %.6f", lat, lng)
    }

    /// 记录页展示：先经度后纬度
    var lngLatText: String {
        String(format: "经度 %.6f  纬度 %.6f", lng, lat)
    }

    var timeText: String {
        let f = DateFormatter()
        let cal = Calendar.current
        if cal.isDateInToday(ts) {
            f.dateFormat = "今天 HH:mm"
        } else if cal.isDateInYesterday(ts) {
            f.dateFormat = "昨天 HH:mm"
        } else {
            f.dateFormat = "MM-dd HH:mm"
        }
        return f.string(from: ts)
    }
}
