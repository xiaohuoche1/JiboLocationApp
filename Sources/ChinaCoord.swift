import CoreLocation

/// 坐标系换算：系统定位给的是 WGS-84，高德栅格瓦片是 GCJ-02，不换算会偏几百米。
/// App 内部（地图、记录、落点）统一用 GCJ-02；只在「读系统定位」「写模拟定位」两个边界换算。
enum ChinaCoord {
    private static let a = 6378245.0
    private static let ee = 0.00669342162296594323

    static func outOfChina(_ lat: Double, _ lng: Double) -> Bool {
        if lng < 72.004 || lng > 137.8347 { return true }
        if lat < 0.8293 || lat > 55.8271 { return true }
        return false
    }

    private static func transformLat(_ x: Double, _ y: Double) -> Double {
        var ret = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * sqrt(abs(x))
        ret += (20.0 * sin(6.0 * x * .pi) + 20.0 * sin(2.0 * x * .pi)) * 2.0 / 3.0
        ret += (20.0 * sin(y * .pi) + 40.0 * sin(y / 3.0 * .pi)) * 2.0 / 3.0
        ret += (160.0 * sin(y / 12.0 * .pi) + 320 * sin(y * .pi / 30.0)) * 2.0 / 3.0
        return ret
    }

    private static func transformLng(_ x: Double, _ y: Double) -> Double {
        var ret = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * sqrt(abs(x))
        ret += (20.0 * sin(6.0 * x * .pi) + 20.0 * sin(2.0 * x * .pi)) * 2.0 / 3.0
        ret += (20.0 * sin(x * .pi) + 40.0 * sin(x / 3.0 * .pi)) * 2.0 / 3.0
        ret += (150.0 * sin(x / 12.0 * .pi) + 300.0 * sin(x / 30.0 * .pi)) * 2.0 / 3.0
        return ret
    }

    /// WGS-84 → GCJ-02
    static func gcj(_ c: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        let lat = c.latitude, lng = c.longitude
        guard !outOfChina(lat, lng) else { return c }
        var dLat = transformLat(lng - 105.0, lat - 35.0)
        var dLng = transformLng(lng - 105.0, lat - 35.0)
        let radLat = lat / 180.0 * .pi
        var magic = sin(radLat)
        magic = 1 - ee * magic * magic
        let sqrtMagic = sqrt(magic)
        dLat = (dLat * 180.0) / ((a * (1 - ee)) / (magic * sqrtMagic) * .pi)
        dLng = (dLng * 180.0) / (a / sqrtMagic * cos(radLat) * .pi)
        return CLLocationCoordinate2D(latitude: lat + dLat, longitude: lng + dLng)
    }

    /// GCJ-02 → WGS-84（数值逼近，误差在厘米级）
    static func wgs(_ c: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        guard !outOfChina(c.latitude, c.longitude) else { return c }
        var lat = c.latitude, lng = c.longitude
        for _ in 0..<4 {
            let g = gcj(CLLocationCoordinate2D(latitude: lat, longitude: lng))
            lat -= g.latitude - c.latitude
            lng -= g.longitude - c.longitude
        }
        return CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    /// 距离（米），用于提示偏差
    static func meters(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }
}
