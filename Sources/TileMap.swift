import SwiftUI
import UIKit
import CoreLocation

// MARK: - 瓦片加载

/// 高德浅色栅格瓦片（style=8），和系统地图同源，免 key
final class TileLoader {
    static let shared = TileLoader()

    private let cache = NSCache<NSString, UIImage>()
    private var inFlight = Set<String>()
    private let lock = NSLock()
    private var session: URLSession

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.requestCachePolicy = .returnCacheDataElseLoad
        cfg.timeoutIntervalForRequest = 12
        cfg.httpMaximumConnectionsPerHost = 10
        session = URLSession(configuration: cfg)
        cache.countLimit = 420
    }

    static func key(_ z: Int, _ x: Int, _ y: Int) -> String { "\(z)_\(x)_\(y)" }

    func cached(_ key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    /// 回调一定在主线程；同一张瓦片并发只发一次请求
    func load(_ z: Int, _ x: Int, _ y: Int, done: @escaping (UIImage?) -> Void) {
        let key = Self.key(z, x, y)
        if let hit = cache.object(forKey: key as NSString) {
            done(hit)
            return
        }

        lock.lock()
        if inFlight.contains(key) {
            lock.unlock()
            return
        }
        inFlight.insert(key)
        lock.unlock()

        guard let url = Self.tileURL(z: z, x: x, y: y) else {
            finish(key, nil, done)
            return
        }

        let task = session.dataTask(with: url) { [weak self] data, _, _ in
            var image: UIImage?
            if let data = data, let img = UIImage(data: data) {
                // 先解码，避免落在主线程首次绘制时卡一下
                image = img.preparingForDisplay() ?? img
            }
            if let img = image {
                self?.cache.setObject(img, forKey: key as NSString)
            }
            self?.finish(key, image, done)
        }
        task.resume()
    }

    /// 高德没有低层级全球图（z≤6 返回空白），缩到看全球时改用浅灰世界底图
    static func tileURL(z: Int, x: Int, y: Int) -> URL? {
        if z <= 6 {
            return URL(string: "https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Light_Gray_Base/MapServer/tile/\(z)/\(y)/\(x)")
        }
        let host = "webrd0\(abs(x + y) % 4 + 1).is.autonavi.com"
        return URL(string: "https://\(host)/appmaptile?lang=zh_cn&size=1&scl=2&style=8&x=\(x)&y=\(y)&z=\(z)")
    }

    private func finish(_ key: String, _ image: UIImage?, _ done: @escaping (UIImage?) -> Void) {
        lock.lock()
        inFlight.remove(key)
        lock.unlock()
        DispatchQueue.main.async { done(image) }
    }
}

// MARK: - 自绘地图

/// 世界像素宽高（z=15 下 256 * 2^15）
private let kWorldSize: Double = 256.0 * 32768.0

/// 高德瓦片地图：拖拽平移、双指缩放、长按取点。不依赖 MapKit 的渲染栈。
final class AMapTileUIView: UIView, UIGestureRecognizerDelegate {

    static let zBase = 15
    static let worldSize = kWorldSize

    private(set) var centerWorld = CGPoint(x: kWorldSize / 2, y: kWorldSize / 2)
    private var scale: CGFloat = 1
    private var minScale: CGFloat = 0.00002
    private var maxScale: CGFloat = 30

    var onCenterChange: ((CLLocationCoordinate2D) -> Void)?
    var onLongPress: ((CLLocationCoordinate2D) -> Void)?
    var onLoadState: ((Bool) -> Void)?   // true=有瓦片，false=一张都没加载出来

    /// 所有瓦片放在这个容器里，拖动/缩放/旋转都只动容器，不重排
    private let tileHost = UIView()
    private var headingDegrees: Double = 0
    private var layoutHeading: Double = -999
    private var followHeading = false

    /// 定位点（地理坐标，独立于地图中心）：拖动/缩放时它跟着地理位置走
    var markerCoordinate: CLLocationCoordinate2D? {
        didSet { updateMarkerOffset() }
    }
    var onMarkerOffset: ((CGPoint) -> Void)?
    private var markerBase: CGPoint = .zero
    var onDoubleTap: (() -> Void)?

    private var tileViews: [String: UIImageView] = [:]
    private var panStart: CGPoint = .zero
    private var didLoadAny = false
    private var triedCount = 0
    private var failedCount = 0

    // MARK: 坐标换算

    static func worldPoint(_ c: CLLocationCoordinate2D) -> CGPoint {
        let x = (c.longitude + 180) / 360 * worldSize
        let s = sin(c.latitude * .pi / 180)
        let y = (0.5 - log((1 + s) / (1 - s)) / (4 * .pi)) * worldSize
        return CGPoint(x: x, y: y)
    }

    static func coordinate(_ p: CGPoint) -> CLLocationCoordinate2D {
        let lng = p.x / worldSize * 360 - 180
        let n = Double.pi - 2 * Double.pi * p.y / worldSize
        let lat = 180 / Double.pi * atan(0.5 * (exp(n) - exp(-n)))
        return CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    var currentCoordinate: CLLocationCoordinate2D { Self.coordinate(centerWorld) }

    // MARK: 生命周期

    init() {
        super.init(frame: .zero)
        backgroundColor = UIColor(red: 0.925, green: 0.925, blue: 0.933, alpha: 1)
        clipsToBounds = true
        isMultipleTouchEnabled = true
        tileHost.isUserInteractionEnabled = false
        addSubview(tileHost)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.delegate = self
        addGestureRecognizer(pan)

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinch.delegate = self
        addGestureRecognizer(pinch)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)

        let press = UILongPressGestureRecognizer(target: self, action: #selector(handlePress(_:)))
        // 长按阈值放宽一些，慢慢拖动时不会误判成长按把地图钉回手指位置
        press.minimumPressDuration = 0.85
        press.allowableMovement = 8
        addGestureRecognizer(press)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func gestureRecognizer(_ g: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }

    // MARK: 对外

    /// 每世界像素对应多少米（与缩放无关，只跟纬度有关）
    static func metersPerWorldPixel(_ latitude: Double) -> Double {
        156543.03392 * cos(latitude * .pi / 180) / Double(1 << zBase)
    }

    /// 让屏幕横向正好覆盖 meters 米
    func zoom(toMeters meters: CGFloat, latitude: Double, animated: Bool = true) {
        guard bounds.width > 1, meters > 1 else { return }
        let perPixel = CGFloat(Self.metersPerWorldPixel(latitude))
        let worldWidth = meters / perPixel
        let target = min(maxScale, max(minScale, bounds.width / worldWidth))
        guard abs(target - scale) > 1e-9 else { return }
        scale = target
        setNeedsLayout()
        if animated {
            UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseInOut]) {
                self.layoutIfNeeded()
            }
        } else {
            layoutIfNeeded()
        }
        onCenterChange?(currentCoordinate)
    }

    func setCenter(_ c: CLLocationCoordinate2D, animated: Bool) {
        centerWorld = Self.worldPoint(c)
        setNeedsLayout()
        if animated {
            UIView.animate(withDuration: 0.5, delay: 0, options: [.curveEaseInOut]) {
                self.layoutIfNeeded()
            }
        } else {
            layoutIfNeeded()
        }
    }

    /// 跟随手机方向：地图随朝向旋转（再调用一次 follow=false 回正北）
    func setHeading(_ degrees: Double, follow: Bool) {
        let changed = follow != followHeading
        headingDegrees = degrees
        followHeading = follow
        let drift = abs(degrees - layoutHeading)
        if changed || drift > 12 {
            setNeedsLayout()
            layoutIfNeeded()
        } else {
            applyHostTransform()
        }
    }

    func setScale(_ s: CGFloat) {
        scale = min(maxScale, max(minScale, s))
        setNeedsLayout()
    }

    /// 按倍率缩放（以屏幕中心为锚点）
    func zoom(by factor: CGFloat, animated: Bool) {
        let target = min(maxScale, max(minScale, scale * factor))
        guard abs(target - scale) > 0.0001 else { return }
        scale = target
        // 必须先标脏，layoutIfNeeded 才会真的重排；否则点了没反应
        setNeedsLayout()
        if animated {
            UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut]) {
                self.layoutIfNeeded()
            }
        } else {
            layoutIfNeeded()
        }
        onCenterChange?(currentCoordinate)
    }

    // MARK: 手势

    /// 拖动时只做图层位移，不重排瓦片，松手/位移够大时才重排，避免掉帧
    @objc private func handlePan(_ g: UIPanGestureRecognizer) {
        switch g.state {
        case .began:
            resetPreview()
        case .changed:
            let t = g.translation(in: self)
            let v = t.applying(tileHost.transform.inverted())
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            tileHost.layer.sublayerTransform = CATransform3DMakeTranslation(v.x, v.y, 0)
            CATransaction.commit()
            onMarkerOffset?(CGPoint(x: markerBase.x + t.x, y: markerBase.y + t.y))
            if hypot(t.x, t.y) > 150 {
                applyPan(t)
                g.setTranslation(.zero, in: self)
            }
        case .ended, .cancelled, .failed:
            let t = g.translation(in: self)
            if abs(t.x) > 0.5 || abs(t.y) > 0.5 { applyPan(t) }
            resetPreview()
            setNeedsLayout()
            layoutIfNeeded()
            onCenterChange?(currentCoordinate)
        default:
            break
        }
    }

    private func applyPan(_ screenT: CGPoint) {
        let t = screenT.applying(tileHost.transform.inverted())
        var p = CGPoint(x: centerWorld.x - t.x / scale, y: centerWorld.y - t.y / scale)
        p.y = min(CGFloat(kWorldSize) - 1, max(1, p.y))
        var wrapped = p.x.truncatingRemainder(dividingBy: CGFloat(kWorldSize))
        if wrapped < 0 { wrapped += CGFloat(kWorldSize) }
        p.x = wrapped
        centerWorld = p
        resetPreview()
        setNeedsLayout()
        layoutIfNeeded()
    }

    private func resetPreview() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tileHost.layer.sublayerTransform = CATransform3DIdentity
        CATransaction.commit()
    }

    /// 双指缩放同样先预览、松手再按新比例重排
    private var pinchAnchor: CGPoint = .zero
    private var pinchBaseScale: CGFloat = 1

    @objc private func handlePinch(_ g: UIPinchGestureRecognizer) {
        switch g.state {
        case .began:
            pinchAnchor = tileHost.convert(g.location(in: self), from: self)
            pinchBaseScale = scale
        case .changed:
            let s = min(maxScale, max(minScale, pinchBaseScale * g.scale)) / pinchBaseScale
            let a = pinchAnchor
            let t = CATransform3DConcat(CATransform3DMakeTranslation(a.x, a.y, 0),
                     CATransform3DConcat(CATransform3DMakeScale(s, s, 1),
                                         CATransform3DMakeTranslation(-a.x, -a.y, 0)))
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            tileHost.layer.sublayerTransform = t
            CATransaction.commit()
            let mid = CGPoint(x: bounds.midX, y: bounds.midY)
            let anchorSelf = tileHost.convert(pinchAnchor, to: self)
            let absPt = CGPoint(x: mid.x + markerBase.x, y: mid.y + markerBase.y)
            let scaled = CGPoint(x: anchorSelf.x + (absPt.x - anchorSelf.x) * s,
                                 y: anchorSelf.y + (absPt.y - anchorSelf.y) * s)
            onMarkerOffset?(CGPoint(x: scaled.x - mid.x, y: scaled.y - mid.y))
        case .ended, .cancelled, .failed:
            commitPinch(anchor: pinchAnchor,
                        newScale: min(maxScale, max(minScale, pinchBaseScale * g.scale)))
        default:
            break
        }
    }

    private func commitPinch(anchor: CGPoint, newScale: CGFloat) {
        guard bounds.width > 1 else { return }
        let hostMid = CGPoint(x: tileHost.bounds.midX, y: tileHost.bounds.midY)
        let worldX = centerWorld.x + (anchor.x - hostMid.x) / scale
        let worldY = centerWorld.y + (anchor.y - hostMid.y) / scale
        scale = newScale
        centerWorld = CGPoint(x: worldX - (anchor.x - hostMid.x) / newScale,
                              y: worldY - (anchor.y - hostMid.y) / newScale)
        resetPreview()
        setNeedsLayout()
        layoutIfNeeded()
        onCenterChange?(currentCoordinate)
    }

    /// 双击：以点按位置为中心放大一倍
    @objc private func handleDoubleTap(_ g: UITapGestureRecognizer) {
        guard bounds.width > 1 else { return }
        let a = tileHost.convert(g.location(in: self), from: self)
        let hostMid = CGPoint(x: tileHost.bounds.midX, y: tileHost.bounds.midY)
        let newScale = min(maxScale, scale * 2)
        guard newScale > scale else { return }
        let worldX = centerWorld.x + (a.x - hostMid.x) / scale
        let worldY = centerWorld.y + (a.y - hostMid.y) / scale
        scale = newScale
        centerWorld = CGPoint(x: worldX - (a.x - hostMid.x) / newScale,
                              y: worldY - (a.y - hostMid.y) / newScale)
        setNeedsLayout()
        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut]) {
            self.layoutIfNeeded()
        }
        onCenterChange?(currentCoordinate)
    }

    @objc private func handlePress(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began else { return }
        let p = tileHost.convert(g.location(in: self), from: self)
        let hostMid = CGPoint(x: tileHost.bounds.midX, y: tileHost.bounds.midY)
        let world = CGPoint(x: centerWorld.x + (p.x - hostMid.x) / scale,
                            y: centerWorld.y + (p.y - hostMid.y) / scale)
        let coordinate = Self.coordinate(world)
        onLongPress?(coordinate)
    }

    // MARK: 排版

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 1, bounds.height > 1 else { return }

        // 容器比屏幕大一圈，旋转后四角才不会露底
        let cover = coverageFactor()
        tileHost.transform = .identity
        tileHost.frame = CGRect(x: bounds.midX - bounds.width * cover / 2,
                                y: bounds.midY - bounds.height * cover / 2,
                                width: bounds.width * cover,
                                height: bounds.height * cover)
        let hostW = tileHost.bounds.width
        let hostH = tileHost.bounds.height
        layoutHeading = headingDegrees

        let zFloat = log2(Double(scale)) + Double(Self.zBase) + 1.0
        let tileZ = max(1, min(18, Int(zFloat.rounded())))
        let factor = pow(2.0, Double(tileZ - Self.zBase))     // 每世界像素多少瓦片像素
        let tileScale = scale / CGFloat(factor)               // 瓦片显示缩放
        let tileScreen = 256 * tileScale
        let tilesPerAxis = 1 << tileZ

        let halfW = hostW / 2 / scale
        let halfH = hostH / 2 / scale
        let minX = centerWorld.x - halfW, maxX = centerWorld.x + halfW
        let minY = centerWorld.y - halfH, maxY = centerWorld.y + halfH

        // 外圈多备两环，拖动时边缘不容易闪白
        let margin = 2
        let tx0 = max(0, Int(floor(minX * factor / 256)) - margin)
        let tx1 = min(tilesPerAxis - 1, Int(floor(maxX * factor / 256)) + margin)
        let ty0 = max(0, Int(floor(minY * factor / 256)) - margin)
        let ty1 = min(tilesPerAxis - 1, Int(floor(maxY * factor / 256)) + margin)
        guard tx0 <= tx1, ty0 <= ty1 else { return }

        var alive = Set<String>()

        for ty in ty0...ty1 {
            for tx in tx0...tx1 {
                let key = TileLoader.key(tileZ, tx, ty)
                alive.insert(key)

                let worldX = Double(tx) * 256 / factor
                let worldY = Double(ty) * 256 / factor
                let originX = CGFloat((worldX - Double(centerWorld.x)) * Double(scale)) + hostW / 2
                let originY = CGFloat((worldY - Double(centerWorld.y)) * Double(scale)) + hostH / 2
                let pixel = 1.0 / UIScreen.main.scale
                let alignedX = (originX / pixel).rounded() * pixel
                let alignedY = (originY / pixel).rounded() * pixel
                let alignedW = (tileScreen / pixel).rounded() * pixel + pixel
                let frame = CGRect(x: alignedX, y: alignedY, width: alignedW, height: alignedW)

                let view = tileViews[key] ?? makeTileView(key)
                view.frame = frame
                if view.image == nil {
                    loadTile(tileZ, tx, ty, key)
                }
            }
        }

        let stale = tileViews.keys.filter { !alive.contains($0) }
        for key in stale {
            tileViews[key]?.removeFromSuperview()
            tileViews.removeValue(forKey: key)
        }

        applyHostTransform()
        updateMarkerOffset()
    }

    /// 把定位点换算成离屏幕中心的偏移（含跟随朝向时的旋转）
    private func updateMarkerOffset() {
        guard bounds.width > 1 else { return }
        guard let m = markerCoordinate else {
            markerBase = .zero
            onMarkerOffset?(.zero)
            return
        }
        let wp = Self.worldPoint(m)
        var dx = wp.x - centerWorld.x
        let world = CGFloat(kWorldSize)
        if abs(dx) > world / 2 { dx -= dx > 0 ? world : -world }
        let dy = wp.y - centerWorld.y
        var p = CGPoint(x: dx * scale, y: dy * scale)
        if followHeading {
            let a = -headingDegrees * Double.pi / 180
            let cs = CGFloat(cos(a)), sn = CGFloat(sin(a))
            p = CGPoint(x: p.x * cs - p.y * sn, y: p.x * sn + p.y * cs)
        }
        markerBase = p
        onMarkerOffset?(p)
    }

    /// 当前朝向下，容器要放大多少倍才能盖住屏幕
    private func coverageFactor() -> CGFloat {
        guard followHeading else { return 1 }
        let a = CGFloat(headingDegrees * Double.pi / 180)
        let w = bounds.width, h = bounds.height
        let ca = abs(cos(a)), sa = abs(sin(a))
        let needW = w * ca + h * sa
        let needH = w * sa + h * ca
        return min(2.6, max(1, max(needW / w, needH / h)))
    }

    private func applyHostTransform() {
        let angle = followHeading ? -headingDegrees * .pi / 180 : 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tileHost.transform = CGAffineTransform(rotationAngle: CGFloat(angle))
        CATransaction.commit()
    }

    private func makeTileView(_ key: String) -> UIImageView {
        let v = UIImageView()
        v.contentMode = .scaleToFill
        v.layer.magnificationFilter = .trilinear
        v.layer.minificationFilter = .trilinear
        v.layer.allowsEdgeAntialiasing = true
        v.layer.shouldRasterize = false
        v.backgroundColor = UIColor(red: 0.925, green: 0.925, blue: 0.933, alpha: 1)
        v.isUserInteractionEnabled = false
        tileHost.addSubview(v)
        tileViews[key] = v
        return v
    }

    private func loadTile(_ z: Int, _ x: Int, _ y: Int, _ key: String) {
        triedCount += 1
        TileLoader.shared.load(z, x, y) { [weak self] image in
            guard let self = self else { return }
            guard let image = image else {
                self.failedCount += 1
                if !self.didLoadAny && self.failedCount >= 3 {
                    self.onLoadState?(false)
                }
                return
            }
            if !self.didLoadAny {
                self.didLoadAny = true
                self.onLoadState?(true)
            }
            guard let view = self.tileViews[key] else { return }
            if view.image == nil {
                view.alpha = 0
                view.image = image
                UIView.animate(withDuration: 0.16, delay: 0, options: [.curveEaseOut]) {
                    view.alpha = 1
                }
            } else {
                view.image = image
            }
        }
    }
}

// MARK: - SwiftUI 包装

struct AMapView: UIViewRepresentable {
    var focus: CLLocationCoordinate2D
    var focusToken: Int
    var zoomDelta: Int
    var fitMeters: CGFloat
    var fitToken: Int
    var headingDegrees: Double
    var followHeading: Bool
    var onDoubleTap: () -> Void
    var onCenterChange: (CLLocationCoordinate2D) -> Void
    var onLongPress: (CLLocationCoordinate2D) -> Void
    var onLoadState: (Bool) -> Void
    var marker: CLLocationCoordinate2D
    var onMarkerOffset: (CGPoint) -> Void

    final class Coordinator {
        var token = -1
        var zoom = 0
        var fit = -1
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> AMapTileUIView {
        let view = AMapTileUIView()
        view.setCenter(focus, animated: false)
        context.coordinator.token = focusToken
        context.coordinator.zoom = zoomDelta
        context.coordinator.fit = fitToken
        view.onCenterChange = onCenterChange
        view.onLongPress = onLongPress
        view.onLoadState = onLoadState
        view.onDoubleTap = onDoubleTap
        view.onMarkerOffset = onMarkerOffset
        view.markerCoordinate = marker
        return view
    }

    func updateUIView(_ uiView: AMapTileUIView, context: Context) {
        if context.coordinator.token != focusToken {
            context.coordinator.token = focusToken
            uiView.setCenter(focus, animated: true)
        }
        uiView.onMarkerOffset = onMarkerOffset
        uiView.markerCoordinate = marker
        uiView.setHeading(headingDegrees, follow: followHeading)
        if context.coordinator.fit != fitToken {
            context.coordinator.fit = fitToken
            uiView.setCenter(focus, animated: false)
            uiView.zoom(toMeters: fitMeters, latitude: focus.latitude, animated: true)
        }
        if context.coordinator.zoom != zoomDelta {
            let step = zoomDelta - context.coordinator.zoom
            context.coordinator.zoom = zoomDelta
        context.coordinator.fit = fitToken
            uiView.zoom(by: pow(1.8, CGFloat(step)), animated: true)
        }
    }
}

// MARK: - 指南针（磁力计 / 真北）

final class HeadingReader: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var degrees: Double = 0
    @Published var available = false

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.headingFilter = 1
    }

    func start() {
        guard CLLocationManager.headingAvailable() else { return }
        manager.startUpdatingHeading()
    }

    func stop() {
        manager.stopUpdatingHeading()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        if !available { available = true }
        let value = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        withAnimation(.easeOut(duration: 0.18)) {
            degrees = value
        }
    }

    func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool { false }
}

struct CompassBadge: View {
    @ObservedObject var heading: HeadingReader

    private var trimmed: Double { heading.degrees.truncatingRemainder(dividingBy: 360) }

    private var cardinals: [(name: String, angle: Double)] {
        [("北", 0), ("东", 90), ("南", 180), ("西", 270)]
    }

    var body: some View {
        ZStack {
            // 玻璃底
            Circle().fill(.ultraThinMaterial)
            Circle().fill(Color.white.opacity(0.62))
            Circle().strokeBorder(Color.white.opacity(0.95), lineWidth: 1.2)
            Circle().strokeBorder(Theme.stroke, lineWidth: 1)

            // 刻度盘 + N，随朝向转
            ZStack {
                ForEach(0..<36) { i in
                    let major = i % 9 == 0
                    Capsule()
                        .fill(major ? Theme.text.opacity(0.34) : Theme.textFaint.opacity(0.28))
                        .frame(width: major ? 1.5 : 0.9, height: major ? 5 : 2.8)
                        .offset(y: -17)
                        .rotationEffect(.degrees(Double(i) * 10))
                }

                ForEach(cardinals, id: \.angle) { item in
                    Text(item.name)
                        .font(.system(size: item.angle == 0 ? 10 : 8.5, weight: item.angle == 0 ? .heavy : .semibold))
                        .foregroundColor(item.angle == 0 ? Theme.accent : Theme.textDim.opacity(0.85))
                        .rotationEffect(.degrees(-item.angle))
                        .offset(y: -23.5)
                        .rotationEffect(.degrees(item.angle))
                }
            }
            .rotationEffect(.degrees(-trimmed))

            // 中心指针（红指北 / 灰指南）
            ZStack {
                Circle().fill(Theme.accent).frame(width: 4.2, height: 4.2)
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: 2.6, height: 8)
                    .offset(y: -5.4)
                Capsule()
                    .fill(Theme.textFaint.opacity(0.65))
                    .frame(width: 2.6, height: 6)
                    .offset(y: 4.6)
            }
            .rotationEffect(.degrees(-trimmed))

            // 顶部固定指示角
            Triangle()
                .fill(Theme.accent)
                .frame(width: 6, height: 5)
                .offset(y: -26.5)
        }
        .frame(width: 54, height: 54)
        .shadow(color: Theme.cardShadow, radius: 12, x: 0, y: 5)
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
