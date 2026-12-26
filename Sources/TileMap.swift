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
        cfg.httpMaximumConnectionsPerHost = 6
        session = URLSession(configuration: cfg)
        cache.countLimit = 220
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

        let host = "webrd0\(abs(x + y) % 4 + 1).is.autonavi.com"
        guard let url = URL(string:
            "https://\(host)/appmaptile?lang=zh_cn&size=1&scl=2&style=8&x=\(x)&y=\(y)&z=\(z)") else {
            finish(key, nil, done)
            return
        }

        let task = session.dataTask(with: url) { [weak self] data, _, _ in
            var image: UIImage?
            if let data = data, let img = UIImage(data: data) { image = img }
            if let img = image {
                self?.cache.setObject(img, forKey: key as NSString)
            }
            self?.finish(key, image, done)
        }
        task.resume()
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
    private var minScale: CGFloat = 0.35
    private var maxScale: CGFloat = 12

    var onCenterChange: ((CLLocationCoordinate2D) -> Void)?
    var onLongPress: ((CLLocationCoordinate2D) -> Void)?
    var onLoadState: ((Bool) -> Void)?   // true=有瓦片，false=一张都没加载出来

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
        backgroundColor = UIColor(red: 0.96, green: 0.95, blue: 0.93, alpha: 1)
        clipsToBounds = true
        isMultipleTouchEnabled = true

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.delegate = self
        addGestureRecognizer(pan)

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinch.delegate = self
        addGestureRecognizer(pinch)

        let press = UILongPressGestureRecognizer(target: self, action: #selector(handlePress(_:)))
        press.minimumPressDuration = 0.45
        press.allowableMovement = 12
        addGestureRecognizer(press)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: 对外

    func setCenter(_ c: CLLocationCoordinate2D, animated: Bool) {
        centerWorld = Self.worldPoint(c)
        setNeedsLayout()
        if animated {
            UIView.animate(withDuration: 0.3, delay: 0, options: [.curveEaseInOut]) {
                self.layoutIfNeeded()
            }
        }
    }

    func setScale(_ s: CGFloat) {
        scale = min(maxScale, max(minScale, s))
        setNeedsLayout()
    }

    // MARK: 手势

    @objc private func handlePan(_ g: UIPanGestureRecognizer) {
        let t = g.translation(in: self)
        switch g.state {
        case .began:
            panStart = centerWorld
        case .changed:
            var p = CGPoint(x: panStart.x - t.x / scale, y: panStart.y - t.y / scale)
            p.y = min(CGFloat(kWorldSize) - 1, max(1, p.y))
            var wrapped = p.x.truncatingRemainder(dividingBy: CGFloat(kWorldSize))
            if wrapped < 0 { wrapped += CGFloat(kWorldSize) }
            p.x = wrapped
            centerWorld = p
            setNeedsLayout()
        case .ended, .cancelled, .failed:
            onCenterChange?(currentCoordinate)
        default:
            break
        }
    }

    @objc private func handlePinch(_ g: UIPinchGestureRecognizer) {
        scale = min(maxScale, max(minScale, scale * g.scale))
        g.scale = 1
        setNeedsLayout()
        if g.state == .ended || g.state == .cancelled {
            onCenterChange?(currentCoordinate)
        }
    }

    @objc private func handlePress(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began else { return }
        let p = g.location(in: self)
        let world = CGPoint(x: centerWorld.x + (p.x - bounds.midX) / scale,
                            y: centerWorld.y + (p.y - bounds.midY) / scale)
        let coordinate = Self.coordinate(world)
        centerWorld = world
        setNeedsLayout()
        onLongPress?(coordinate)
    }

    // MARK: 排版

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 1, bounds.height > 1 else { return }

        let zFloat = log2(Double(scale)) + Double(Self.zBase) + 1.0
        let tileZ = max(3, min(18, Int(zFloat.rounded())))
        let factor = pow(2.0, Double(tileZ - Self.zBase))     // 每世界像素多少瓦片像素
        let tileScale = scale / CGFloat(factor)               // 瓦片显示缩放
        let tileScreen = 256 * tileScale
        let tilesPerAxis = 1 << tileZ

        let halfW = bounds.width / 2 / scale
        let halfH = bounds.height / 2 / scale
        let minX = centerWorld.x - halfW, maxX = centerWorld.x + halfW
        let minY = centerWorld.y - halfH, maxY = centerWorld.y + halfH

        let tx0 = max(0, Int(floor(minX * factor / 256)) - 1)
        let tx1 = min(tilesPerAxis - 1, Int(floor(maxX * factor / 256)) + 1)
        let ty0 = max(0, Int(floor(minY * factor / 256)) - 1)
        let ty1 = min(tilesPerAxis - 1, Int(floor(maxY * factor / 256)) + 1)
        guard tx0 <= tx1, ty0 <= ty1 else { return }

        var alive = Set<String>()

        for ty in ty0...ty1 {
            for tx in tx0...tx1 {
                let key = TileLoader.key(tileZ, tx, ty)
                alive.insert(key)

                let worldX = Double(tx) * 256 / factor
                let worldY = Double(ty) * 256 / factor
                let originX = CGFloat((worldX - Double(centerWorld.x)) * Double(scale)) + bounds.midX
                let originY = CGFloat((worldY - Double(centerWorld.y)) * Double(scale)) + bounds.midY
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
    }

    private func makeTileView(_ key: String) -> UIImageView {
        let v = UIImageView()
        v.contentMode = .scaleToFill
        v.layer.magnificationFilter = .trilinear
        v.layer.minificationFilter = .trilinear
        v.layer.allowsEdgeAntialiasing = true
        v.layer.shouldRasterize = false
        v.backgroundColor = UIColor(red: 0.955, green: 0.945, blue: 0.915, alpha: 1)
        v.isUserInteractionEnabled = false
        addSubview(v)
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
            self.tileViews[key]?.image = image
        }
    }
}

// MARK: - SwiftUI 包装

struct AMapView: UIViewRepresentable {
    var focus: CLLocationCoordinate2D
    var focusToken: Int
    var onCenterChange: (CLLocationCoordinate2D) -> Void
    var onLongPress: (CLLocationCoordinate2D) -> Void
    var onLoadState: (Bool) -> Void

    final class Coordinator {
        var token = -1
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> AMapTileUIView {
        let view = AMapTileUIView()
        view.setCenter(focus, animated: false)
        context.coordinator.token = focusToken
        view.onCenterChange = onCenterChange
        view.onLongPress = onLongPress
        view.onLoadState = onLoadState
        return view
    }

    func updateUIView(_ uiView: AMapTileUIView, context: Context) {
        if context.coordinator.token != focusToken {
            context.coordinator.token = focusToken
            uiView.setCenter(focus, animated: true)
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

    private var text: String {
        let d = Int(heading.degrees.rounded())
        let dirs = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        let idx = Int((Double(d) / 45.0).rounded()) % 8
        return heading.available ? "\(dirs[idx]) \(d)°" : "指南针不可用"
    }

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .fill(Color.white)
                    .frame(width: 40, height: 40)
                    .shadow(color: Theme.cardShadow, radius: 10, x: 0, y: 4)

                Circle()
                    .stroke(Theme.stroke, lineWidth: 1)
                    .frame(width: 40, height: 40)

                // 红针朝北
                ZStack {
                    Capsule()
                        .fill(Theme.accent)
                        .frame(width: 3, height: 9)
                        .offset(y: -8)
                    Capsule()
                        .fill(Theme.textFaint)
                        .frame(width: 3, height: 9)
                        .offset(y: 8)
                }
                .rotationEffect(.degrees(-heading.degrees))

                Circle()
                    .fill(Theme.text)
                    .frame(width: 4, height: 4)
            }
        }
    }
}
