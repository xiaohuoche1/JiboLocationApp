# 季伯定位 JiboLocation v1.0.0

自己写的定位控制台 App：坐标、开关、按应用勾选、生效模式全部在这一页里管，不再碰别人的包。

## 一、界面结构

底栏四格浮动胶囊：**虚拟定位 / 应用选择 / 定位记录 / 我的**。浅色主题，主色 `#0A84FF`，主页地图用 MapKit（中国区数据本身就来自高德，和系统地图一致），中间固定落点。

| 页 | 内容 |
| --- | --- |
| 虚拟定位 | 全屏地图 + 中央落点（白圈蓝点）+ 坐标胶囊；左侧回到落点、右侧三颗圆钮（☆ 收藏当前落点 / 定位到真实位置 / 对准落点）；底部白卡：落点坐标、手动输入经纬度、地点名、总开关、「保存并应用」 |
| 应用选择 | **扫描手机里真实安装的应用**（不是写死的四个），搜索框 + 筛选（全部 / 已选 / 收藏 / 含系统），每行 = 图标 + 应用名 + bundle id + ☆ 收藏 + 勾选框；收藏的应用排最前，右上角「已选 N」，底部全选 / 清空 / 重新扫描 |
| 定位记录 | 保存过的落点列表（最多 30 条），每条显示地点名、坐标、时间，「使用」一键回到该坐标，可单条删除或清空；当前落点标「当前」 |
| 我的 | 品牌头（季伯定位 + 版本）、**开发者：季伯腾**、**生效模式：○ 全局 ○ 指定应用** |

界面预览在 `preview/`（代码绘制，非生图），渲染脚本 `tools/render_ui.py`；图标在 `Resources/Assets.xcassets/AppIcon.appiconset`。

### 应用列表怎么来的

`AppScanner` 两条通道，前者失败自动退后者：

1. `LSApplicationWorkspace` → `defaultWorkspace()` → `allInstalledApplications()`，取 `bundleIdentifier` / `localizedName` / `applicationType` / `bundleURL`，图标从应用目录的 `Info.plist` 里找 `CFBundleIconFiles` 对应 png。
2. 直接扫 `/var/containers/Bundle/Application` 与 `/Applications` 的 `*.app/Info.plist`。

两条都依赖 App 的 `platform-application` + `com.apple.private.security.no-sandbox` 权限（`Entitlements.plist` 已带），普通签名的沙盒 App 扫不到别家应用，这是 iOS 的硬限制。

## 二、配置契约（注入端按这个读）

偏好域：`local.jibo.location`

| Key | 类型 | 含义 |
| --- | --- | --- |
| `Enabled` | Bool | 总开关 |
| `Mode` | Int | `0` 全局 / `1` 指定应用 |
| `Latitude` | Double | 纬度 |
| `Longitude` | Double | 经度 |
| `PlaceName` | String | 地点备注 |
| `ScopedApps` | [String] | 勾选的 bundle id |

每次写入后发一条 Darwin 通知 `local.jibo.location.changed`，注入端挂 `CFNotificationCenterGetDarwinNotifyCenter()` 即可热重载，不用注销。

```objc
// 注入端读法
BOOL on = [(__bridge id)CFPreferencesCopyAppValue(CFSTR("Enabled"), CFSTR("local.jibo.location")) boolValue];
int  mode = [(__bridge id)CFPreferencesCopyAppValue(CFSTR("Mode"), CFSTR("local.jibo.location")) intValue];
```

## 三、写盘路径与权限（重要）

App 先走 `CFPreferencesSetAppValue("local.jibo.location", ...)`，写完回读校验；读不到才落文件。两条路都落在同一个域：

1. **有 platform-application / 无沙盒**（Esign 签名时勾上）：直接写 `/var/mobile/Library/Preferences/local.jibo.location.plist`，`cfprefsd` 生效，注入端 `CFPreferencesCopyAppValue` 直读。
2. **沙盒内**：系统只允许写自身容器，落到 `.../Data/Application/<UUID>/Library/Preferences/local.jibo.location.plist`，key 完全一致。这种装法注入端要按 bundle id（`local.jibo.location`）先找到容器再读该 plist。

所以出包后签名时勾 `platform-application` 最省事；不勾也能用，只是注入端读取路径要换成容器路径。

## 四、构建

仓库里**不放 .xcodeproj**（避免二进制工程漂移），工程由 XcodeGen 现场生成。

GitHub Actions：推上去后 `Build IPA` 会跑 `xcodegen generate` → `xcodebuild`（`CODE_SIGNING_ALLOWED=NO`）→ 产出 `JiboLocation-unsigned.ipa`，下载后用 Esign 签名安装。

本地 macOS：

```bash
brew install xcodegen
xcodegen generate
xcodebuild -project JiboLocation.xcodeproj -scheme JiboLocation \
  -configuration Release -sdk iphoneos \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build
```

## 五、目录

```
JiboLocation/
├── project.yml                    # XcodeGen 工程定义（iOS 15.0 起，仅 iPhone，竖屏）
├── Sources/
│   ├── JiboLocationApp.swift      # @main
│   ├── RootView.swift             # 底栏 + 背景光 + toast
│   ├── LocationView.swift         # 定位页
│   ├── AppListView.swift          # 应用选择页
│   ├── MineView.swift             # 我的页（开发者 + 生效模式）
│   ├── Store.swift                # 状态与写盘调度
│   ├── PrefBridge.swift           # local.jibo.location 读写 + 通知
│   ├── Models.swift               # 目标应用清单、生效模式
│   └── Theme.swift                # 配色、GlassCard 等组件
├── Resources/
│   ├── Info.plist
│   └── Assets.xcassets            # AppIcon（代码绘制）
├── tools/
│   ├── make_assets.py             # 画图标并导出各尺寸
│   └── render_preview.py          # 画三张界面预览
└── .github/workflows/build-ipa.yml
```

## 六、还需要你确认的两件事

1. **bundle id 是占位值**。`Models.swift` 里四个应用的 id 按常见包名写的，装机后请在「应用选择」页看一眼，和真机不一致就改那一行（`app.id` 同时是注入端匹配进程的依据）。
2. **注入端还没做**。这一版只到 UI + 配置落盘 + 通知，位置改写那部分（SpringBoard / 目标进程里换 `CLLocationManager` 回传）按上面的 key 接就行，要不要我接着写成无根/隐根双 deb，说一声。
