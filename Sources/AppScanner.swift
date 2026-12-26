import Foundation
import UIKit

/// 扫描手机里真实安装的应用。
/// 优先走 LSApplicationWorkspace（巨魔/免沙盒下可用），拿不到就退化成扫应用目录。
enum AppScanner {

    static func scan() -> [InstalledApp] {
        var list = viaWorkspace()
        if list.isEmpty { list = viaDirectories() }

        var seen = Set<String>()
        let cleaned = list.filter { app in
            guard !app.id.isEmpty, !app.id.hasPrefix("local.jibo.") else { return false }
            if app.id.lowercased().contains(".appex") { return false }
            return seen.insert(app.id).inserted
        }
        return cleaned.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    // MARK: - 私有 API 通道

    private static func viaWorkspace() -> [InstalledApp] {
        guard let raw = NSClassFromString("LSApplicationWorkspace"),
              let cls = (raw as AnyObject) as? NSObject else { return [] }
        let wsSel = NSSelectorFromString("defaultWorkspace")
        guard cls.responds(to: wsSel), let wsRaw = cls.perform(wsSel),
              let ws = wsRaw.takeUnretainedValue() as? NSObject else { return [] }

        let listSel = NSSelectorFromString("allInstalledApplications")
        guard ws.responds(to: listSel), let arrRaw = ws.perform(listSel),
              let proxies = arrRaw.takeUnretainedValue() as? [NSObject] else { return [] }

        var out: [InstalledApp] = []
        for proxy in proxies {
            guard let bid = string(proxy, "bundleIdentifier") else { continue }
            let name = string(proxy, "localizedName") ?? bid
            let type = (string(proxy, "applicationType") ?? "").lowercased()
            let isSystem = type.contains("system")

            var iconPath: String?
            if let url = value(proxy, "bundleURL") as? URL {
                iconPath = iconFile(in: url.path)
            }
            out.append(InstalledApp(id: bid, name: name, isSystem: isSystem, iconPath: iconPath))
        }
        return out
    }

    private static func value(_ obj: NSObject, _ key: String) -> Any? {
        guard obj.responds(to: NSSelectorFromString(key)) else { return nil }
        return obj.value(forKey: key)
    }

    private static func string(_ obj: NSObject, _ key: String) -> String? {
        value(obj, key) as? String
    }

    // MARK: - 目录扫描通道

    private static func viaDirectories() -> [InstalledApp] {
        let roots: [(String, Bool)] = [
            ("/var/containers/Bundle/Application", false),
            ("/Applications", true)
        ]
        let fm = FileManager.default
        var out: [InstalledApp] = []

        for (root, systemRoot) in roots {
            guard let subs = try? fm.contentsOfDirectory(atPath: root) else { continue }
            for sub in subs {
                let dir = root + "/" + sub
                var bundles: [String] = []
                if sub.hasSuffix(".app") {
                    bundles = [dir]
                } else if let inner = try? fm.contentsOfDirectory(atPath: dir) {
                    bundles = inner.filter { $0.hasSuffix(".app") }.map { dir + "/" + $0 }
                }
                for bundle in bundles {
                    guard let info = NSDictionary(contentsOfFile: bundle + "/Info.plist") as? [String: Any],
                          let bid = info["CFBundleIdentifier"] as? String else { continue }
                    if bid.lowercased().contains(".appex") { continue }
                    let name = (info["CFBundleDisplayName"] as? String)
                        ?? (info["CFBundleName"] as? String)
                        ?? bid
                    let isSystem = systemRoot || bundle.hasPrefix("/System")
                    out.append(InstalledApp(id: bid, name: name, isSystem: isSystem,
                                            iconPath: iconFile(in: bundle)))
                }
            }
        }
        return out
    }

    // MARK: - 图标

    static func iconFile(in bundlePath: String) -> String? {
        let fm = FileManager.default
        var bases: [String] = []

        if let info = NSDictionary(contentsOfFile: bundlePath + "/Info.plist") as? [String: Any] {
            let keys = ["CFBundleIcons", "CFBundleIcons~ipad"]
            for key in keys {
                if let icons = info[key] as? [String: Any],
                   let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
                   let files = primary["CFBundleIconFiles"] as? [String] {
                    bases.append(contentsOf: files)
                }
            }
            if bases.isEmpty, let single = info["CFBundleIconFile"] as? String {
                bases.append(single)
            }
        }

        for base in bases.reversed() {
            let stem = base.hasSuffix(".png") ? String(base.dropLast(4)) : base
            for suffix in ["@3x.png", "@2x.png", ".png", "@3x~iphone.png", "@2x~iphone.png"] {
                let path = bundlePath + "/" + stem + suffix
                if fm.fileExists(atPath: path) { return path }
            }
        }

        if let items = try? fm.contentsOfDirectory(atPath: bundlePath) {
            let pngs = items.filter { $0.lowercased().hasSuffix(".png") }
                .sorted()
                .reversed()
            for name in pngs where name.lowercased().hasPrefix("appicon")
                                    || name.lowercased().hasPrefix("icon") {
                return bundlePath + "/" + name
            }
        }
        return nil
    }
}

/// 图标解码缓存（列表滚动时不重复读盘）
final class AppIconCache {
    static let shared = AppIconCache()
    private let cache = NSCache<NSString, UIImage>()

    func image(path: String?) -> UIImage? {
        guard let path = path, !path.isEmpty else { return nil }
        let key = path as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let img = UIImage(contentsOfFile: path) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }
}
