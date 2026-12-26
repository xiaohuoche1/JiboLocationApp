import SwiftUI
import MapKit

/// 苹果地图（MapKit）：系统地图栈渲染，国内底图即高德数据
struct AppleMapView: UIViewRepresentable {
    var center: CLLocationCoordinate2D
    var focusToken: Int
    var onCenterChange: (CLLocationCoordinate2D) -> Void
    var onLongPress: (CLLocationCoordinate2D) -> Void

    final class Coord: NSObject, MKMapViewDelegate {
        var token = -1
        var suppress = false
        var onCenterChange: ((CLLocationCoordinate2D) -> Void)?
        weak var map: MKMapView?

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            guard !suppress else { return }
            onCenterChange?(mapView.centerCoordinate)
        }

        func setCenter(_ c: CLLocationCoordinate2D, animated: Bool) {
            guard let map = map else { return }
            var region = map.region
            region.center = c
            if region.span.latitudeDelta <= 0 || region.span.latitudeDelta > 120 {
                region.span = MKCoordinateSpan(latitudeDelta: 0.004, longitudeDelta: 0.004)
            }
            suppress = true
            map.setRegion(region, animated: animated)
            let delay = animated ? 0.6 : 0.15
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.suppress = false
            }
        }
    }

    func makeCoordinator() -> Coord {
        let c = Coord()
        c.onCenterChange = onCenterChange
        return c
    }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.delegate = context.coordinator
        map.mapType = .standard
        map.overrideUserInterfaceStyle = .light
        map.showsCompass = false          // 用我们自己的指南针
        map.showsScale = false
        map.showsUserLocation = false     // 地图上不画任何"我的位置"
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.pointOfInterestFilter = .includingAll

        let press = UILongPressGestureRecognizer(target: context.coordinator,
                                                 action: #selector(Coord.handlePress(_:)))
        press.minimumPressDuration = 0.45
        press.allowableMovement = 12
        map.addGestureRecognizer(press)

        context.coordinator.map = map
        context.coordinator.token = focusToken
        context.coordinator.setCenter(center, animated: false)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        guard context.coordinator.token != focusToken else { return }
        context.coordinator.token = focusToken
        context.coordinator.setCenter(center, animated: true)
    }
}

extension AppleMapView.Coord {
    @objc func handlePress(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, let map = map else { return }
        let p = g.location(in: map)
        let coordinate = map.convert(p, toCoordinateFrom: map)
        setCenter(coordinate, animated: true)
        onCenterChange?(coordinate)
    }
}
