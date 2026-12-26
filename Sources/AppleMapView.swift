import SwiftUI
import MapKit

/// 苹果地图（MapKit）：系统地图栈渲染，国内底图即高德数据、自带街道名与楼号注记。
/// 巨魔 / 无沙箱环境里偶尔取不到瓦片，这时由上层自动回退到自绘高德栅格。
struct AppleMapView: UIViewRepresentable {
    var focus: CLLocationCoordinate2D
    var focusToken: Int
    var zoomDelta: Int
    var fitMeters: CGFloat
    var fitToken: Int
    var headingDegrees: Double
    var followHeading: Bool
    var onCenterChange: (CLLocationCoordinate2D) -> Void
    var onLongPress: (CLLocationCoordinate2D) -> Void
    var onDoubleTap: () -> Void
    var onMarkerOffset: (CGPoint) -> Void
    var marker: CLLocationCoordinate2D
    /// 4 秒内一张瓦片都没渲染出来 → 通知上层回退
    var onRenderFailed: () -> Void

    final class Coord: NSObject, MKMapViewDelegate {
        var token = -1
        var zoom = 0
        var fit = -1
        var suppress = false
        var rendered = false
        var onCenterChange: ((CLLocationCoordinate2D) -> Void)?
        var onDoubleTap: (() -> Void)?
        var onLongPress: ((CLLocationCoordinate2D) -> Void)?
        var onMarkerOffset: ((CGPoint) -> Void)?
        var marker: CLLocationCoordinate2D?
        var onRenderFailed: (() -> Void)?
        weak var map: MKMapView?

        func updateMarkerOffset() {
            guard let map = map, let m = marker else {
                onMarkerOffset?(.zero)
                return
            }
            let p = map.convert(m, toPointTo: map)
            onMarkerOffset?(CGPoint(x: p.x - map.bounds.midX, y: p.y - map.bounds.midY))
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            updateMarkerOffset()
            guard !suppress else { return }
            onCenterChange?(mapView.centerCoordinate)
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            updateMarkerOffset()
        }

        func mapViewDidFinishLoadingMap(_ mapView: MKMapView) {
            rendered = true
        }

        func mapViewDidFinishRenderingMap(_ mapView: MKMapView, fullyRendered: Bool) {
            if fullyRendered { rendered = true }
        }

        func watchRender() {
            rendered = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in
                guard let self = self, !self.rendered else { return }
                self.onRenderFailed?()
            }
        }

        func setCenter(_ c: CLLocationCoordinate2D, animated: Bool, span: MKCoordinateSpan? = nil) {
            guard let map = map else { return }
            var region = map.region
            region.center = c
            if let span = span { region.span = span }
            if region.span.latitudeDelta <= 0 || region.span.latitudeDelta > 120 {
                region.span = MKCoordinateSpan(latitudeDelta: 0.004, longitudeDelta: 0.004)
            }
            suppress = true
            map.setRegion(region, animated: animated)
            let delay = animated ? 0.6 : 0.2
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.suppress = false
            }
        }

        func fit(meters: CGFloat, at coordinate: CLLocationCoordinate2D) {
            let latSpan = max(0.0002, Double(meters) / 111_320.0)
            let lngSpan = latSpan / max(0.2, cos(coordinate.latitude * .pi / 180))
            setCenter(coordinate, animated: true,
                      span: MKCoordinateSpan(latitudeDelta: latSpan, longitudeDelta: lngSpan))
        }

        func zoom(by factor: Double) {
            guard let map = map else { return }
            var region = map.region
            region.span = MKCoordinateSpan(latitudeDelta: max(0.00008, region.span.latitudeDelta / factor),
                                           longitudeDelta: max(0.00008, region.span.longitudeDelta / factor))
            suppress = true
            map.setRegion(region, animated: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.suppress = false
            }
        }

        func applyHeading(_ degrees: Double, follow: Bool) {
            guard let map = map else { return }
            var camera = map.camera
            let target = follow ? degrees : 0
            if abs(camera.heading - target) < 0.4 { return }
            camera.heading = target
            map.setCamera(camera, animated: false)
        }

        @objc func handlePress(_ g: UILongPressGestureRecognizer) {
            guard g.state == .began, let map = map else { return }
            let p = g.location(in: map)
            let coordinate = map.convert(p, toCoordinateFrom: map)
            // 不在这里强行挪地图：上层会带着定位点一起平滑平移过去
            onLongPress?(coordinate)
        }

        @objc func handleDoubleTap(_ g: UITapGestureRecognizer) {
            guard let map = map else { return }
            let p = g.location(in: map)
            let target = map.convert(p, toCoordinateFrom: map)
            var region = map.region
            let lat = max(0.00008, region.span.latitudeDelta / 2)
            let lng = max(0.00008, region.span.longitudeDelta / 2)
            region.span = MKCoordinateSpan(latitudeDelta: lat, longitudeDelta: lng)
            region.center = target
            suppress = true
            map.setRegion(region, animated: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.suppress = false
            }
            onDoubleTap?()
        }
    }

    func makeCoordinator() -> Coord {
        let c = Coord()
        c.onCenterChange = onCenterChange
        c.onDoubleTap = onDoubleTap
        c.onLongPress = onLongPress
        c.onMarkerOffset = onMarkerOffset
        c.marker = marker
        c.onRenderFailed = onRenderFailed
        return c
    }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.delegate = context.coordinator
        map.mapType = .standard
        map.overrideUserInterfaceStyle = .light
        map.showsCompass = false
        map.showsScale = false
        map.showsUserLocation = false
        map.isPitchEnabled = false
        map.pointOfInterestFilter = .includingAll
        map.showsBuildings = true
        map.showsTraffic = false

        let press = UILongPressGestureRecognizer(target: context.coordinator,
                                                 action: #selector(Coord.handlePress(_:)))
        press.minimumPressDuration = 0.85
        press.allowableMovement = 8
        map.addGestureRecognizer(press)

        let doubleTap = UITapGestureRecognizer(target: context.coordinator,
                                               action: #selector(Coord.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        map.addGestureRecognizer(doubleTap)

        context.coordinator.map = map
        context.coordinator.token = focusToken
        context.coordinator.zoom = zoomDelta
        context.coordinator.fit = fitToken
        context.coordinator.setCenter(focus, animated: false,
                                      span: MKCoordinateSpan(latitudeDelta: 0.0022, longitudeDelta: 0.0022))
        context.coordinator.watchRender()
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        if context.coordinator.fit != fitToken {
            context.coordinator.fit = fitToken
            context.coordinator.fit(meters: fitMeters, at: focus)
        } else if context.coordinator.token != focusToken {
            context.coordinator.token = focusToken
            context.coordinator.setCenter(focus, animated: true)
        }

        if context.coordinator.zoom != zoomDelta {
            let step = zoomDelta - context.coordinator.zoom
            context.coordinator.zoom = zoomDelta
            context.coordinator.zoom(by: pow(1.8, Double(step)))
        }

        context.coordinator.marker = marker
        context.coordinator.onMarkerOffset = onMarkerOffset
        context.coordinator.applyHeading(headingDegrees, follow: followHeading)
        context.coordinator.updateMarkerOffset()
    }
}
