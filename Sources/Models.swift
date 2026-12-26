import Foundation

/// 一个可被单独控制定位的目标应用
struct TargetApp: Identifiable, Hashable {
    let id: String        // bundle id，注入端按它匹配进程
    let name: String      // 显示名
    let glyph: String     // 图标里的字（自绘，不使用第三方 logo）
    let tint: UInt32      // 图标底色
    let role: String      // 副标题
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
        case .selected: return "只有勾选的应用使用这一份坐标"
        }
    }
}

enum AppCatalog {
    /// bundle id 先按常见包名占位，装机后可在「应用选择」页核对，
    /// 与实际不符时改这里一行即可（详见 README）。
    static let all: [TargetApp] = [
        TargetApp(id: "com.sankuai.meituan.delivery",
                  name: "美团众包",
                  glyph: "美",
                  tint: 0xFFC53D,
                  role: "众包 · 骑手端"),
        TargetApp(id: "com.taobao.fleamarket.rider",
                  name: "蜂鸟众包",
                  glyph: "蜂",
                  tint: 0x35B7FF,
                  role: "众包 · 骑手端"),
        TargetApp(id: "com.jd.jdsd",
                  name: "京东秒送",
                  glyph: "京",
                  tint: 0xFF4D4F,
                  role: "即时零售 · 骑手端"),
        TargetApp(id: "com.dada.driver",
                  name: "达达骑手",
                  glyph: "达",
                  tint: 0xFF8A3D,
                  role: "众包 · 骑手端")
    ]
}
