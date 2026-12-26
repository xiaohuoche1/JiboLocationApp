import SwiftUI
import MapKit
import CoreLocation

struct PlaceHit: Identifiable {
    let id = UUID()
    let name: String
    let address: String
    let coordinate: CLLocationCoordinate2D
}

final class SearchModel: ObservableObject {
    @Published var query = ""
    @Published var results: [PlaceHit] = []
    @Published var loading = false
    @Published var message: String?
    @Published var amapKey: String = UserDefaults.standard.string(forKey: "JiboLocation.AMapKey") ?? ""

    private var appleSearch: MKLocalSearch?
    private var amapTask: URLSessionDataTask?

    func saveKey() {
        UserDefaults.standard.set(amapKey, forKey: "JiboLocation.AMapKey")
    }

    func run(around: CLLocationCoordinate2D) {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else {
            results = []
            message = "输入地名或地址，例如「朔城区张辽路」「天安门」"
            return
        }
        loading = true
        message = nil
        results = []

        if !amapKey.trimmingCharacters(in: .whitespaces).isEmpty {
            runAMap(q, around: around)
        } else {
            runApple(q, around: around)
        }
    }

    // MARK: - 系统地图搜索（免 key）

    private func runApple(_ q: String, around: CLLocationCoordinate2D) {
        appleSearch?.cancel()
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = q
        request.region = MKCoordinateRegion(
            center: around,
            span: MKCoordinateSpan(latitudeDelta: 0.8, longitudeDelta: 0.8))

        let search = MKLocalSearch(request: request)
        appleSearch = search
        search.start { [weak self] response, error in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.loading = false
                if let items = response?.mapItems, !items.isEmpty {
                    self.results = items.prefix(25).map { item in
                        PlaceHit(name: item.name ?? "未命名地点",
                                 address: item.placemark.title ?? "",
                                 coordinate: item.placemark.coordinate)
                    }
                } else {
                    let reason = error == nil ? "没搜到结果" : "搜索服务不可用"
                    self.message = "\(reason)，试试更短的地名，或在下方填高德 key"
                }
            }
        }
    }

    // MARK: - 高德搜索（需要 Web 服务 key）

    private func runAMap(_ q: String, around: CLLocationCoordinate2D) {
        let key = amapKey.trimmingCharacters(in: .whitespaces)
        let kw = q.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? q
        let loc = String(format: "%.6f,%.6f", around.longitude, around.latitude)
        let str = "https://restapi.amap.com/v3/assistant/inputtips?key=\(key)&keywords=\(kw)&location=\(loc)&citylimit=false"
        guard let url = URL(string: str) else {
            loading = false
            return
        }
        amapTask?.cancel()
        amapTask = URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            var hits: [PlaceHit] = []
            if let data = data,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let tips = obj["tips"] as? [[String: Any]] {
                for tip in tips {
                    guard let location = tip["location"] as? String, !location.isEmpty else { continue }
                    let parts = location.split(separator: ",")
                    guard parts.count == 2,
                          let lng = Double(parts[0]), let lat = Double(parts[1]) else { continue }
                    let name = (tip["name"] as? String) ?? "未命名地点"
                    let district = (tip["district"] as? String) ?? ""
                    let address = (tip["address"] as? String) ?? ""
                    hits.append(PlaceHit(name: name,
                                         address: address.isEmpty ? district : "\(district) \(address)",
                                         coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lng)))
                }
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.loading = false
                if hits.isEmpty {
                    self.message = "高德没返回结果，检查 key 是否正确"
                } else {
                    self.results = hits
                }
            }
        }
        amapTask?.resume()
    }
}

struct AddressSearchView: View {
    let around: CLLocationCoordinate2D
    var onPick: (CLLocationCoordinate2D, String) -> Void

    @Environment(\.presentationMode) private var presentation
    @StateObject private var model = SearchModel()
    @State private var showKeyField = false

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                searchBar

                if model.loading {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("正在搜索…").font(.system(size: 12)).foregroundColor(Theme.textDim)
                        Spacer()
                    }
                    .padding(.horizontal, 4)
                }

                if let message = model.message {
                    Text(message)
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.textFaint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }

                if model.results.isEmpty {
                    emptyState
                } else {
                    resultsList
                }

                keySection
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("搜索地址")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { presentation.wrappedValue.dismiss() }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Theme.textFaint)
            TextField("搜地名或地址，如「朔城区张辽路」", text: $model.query)
                .font(.system(size: 13.5))
                .foregroundColor(Theme.text)
                .submitLabel(.search)
                .onSubmit { model.run(around: around) }
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
            Button {
                model.run(around: around)
            } label: {
                Text("搜索")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 28)
                    .background(Capsule().fill(Theme.accent))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(Theme.stroke, lineWidth: 1))
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "mappin.and.ellipse")
                .font(.system(size: 26, weight: .light))
                .foregroundColor(Theme.textFaint)
            Text("搜到地址后点一下，地图落点就移过去")
                .font(.system(size: 11.5))
                .foregroundColor(Theme.textFaint)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
    }

    private var resultsList: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(spacing: 8) {
                ForEach(model.results) { hit in
                    Button {
                        onPick(hit.coordinate, hit.name)
                        presentation.wrappedValue.dismiss()
                    } label: {
                        HStack(spacing: 10) {
                            ZStack {
                                Circle().fill(Theme.accent.opacity(0.10)).frame(width: 32, height: 32)
                                Image(systemName: "mappin")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(Theme.accent)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(hit.name)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(Theme.text)
                                    .lineLimit(1)
                                if !hit.address.isEmpty {
                                    Text(hit.address)
                                        .font(.system(size: 10.5))
                                        .foregroundColor(Theme.textFaint)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 6)
                            Text(String(format: "%.4f, %.4f", hit.coordinate.latitude, hit.coordinate.longitude))
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundColor(Theme.textFaint)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Theme.stroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var keySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { showKeyField.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "key")
                        .font(.system(size: 10, weight: .semibold))
                    Text(model.amapKey.isEmpty ? "换成高德搜索（填 Web 服务 key）" : "高德搜索已启用")
                        .font(.system(size: 11))
                    Image(systemName: showKeyField ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                }
                .foregroundColor(Theme.accent)
            }
            .buttonStyle(.plain)

            if showKeyField {
                HStack(spacing: 8) {
                    TextField("高德开放平台 Web 服务 key", text: $model.amapKey)
                        .font(.system(size: 12, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        .padding(.horizontal, 10)
                        .frame(height: 36)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white))
                    Button {
                        model.saveKey()
                        model.run(around: around)
                    } label: {
                        Text("保存")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .frame(height: 36)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Theme.accentGradient))
                    }
                    .buttonStyle(.plain)
                }
                Text("不填就用系统地图搜索（免 key，也是高德数据）")
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint)
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 8)
    }
}
