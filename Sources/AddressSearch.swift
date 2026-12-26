import SwiftUI
import MapKit
import CoreLocation

struct PlaceHit: Identifiable {
    let id = UUID()
    let name: String
    let address: String
    var coordinate: CLLocationCoordinate2D?
    var completion: MKLocalSearchCompletion?
}

/// 边走边搜：用 MKLocalSearchCompleter 拿系统地图的联想（苹果地图同一份数据）
final class SearchModel: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published var results: [PlaceHit] = []
    @Published var loading = false
    @Published var message: String?
    @Published var resolvingID: UUID?

    private let completer = MKLocalSearchCompleter()
    private var debounce: DispatchWorkItem?
    private var resolveSearch: MKLocalSearch?

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    func configure(around: CLLocationCoordinate2D) {
        completer.region = MKCoordinateRegion(
            center: around,
            span: MKCoordinateSpan(latitudeDelta: 8, longitudeDelta: 8))
    }

    /// 只把输入内容推给联想器，绝不回写输入框，避免拼音首字母被顶掉
    func typed(_ text: String) {
        debounce?.cancel()

        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 1 else {
            results = []
            message = nil
            loading = false
            return
        }

        loading = true
        let work = DispatchWorkItem { [weak self] in
            self?.completer.queryFragment = trimmed
        }
        debounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: work)
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        loading = false
        let hits = completer.results.prefix(30).map { c in
            PlaceHit(name: c.title, address: c.subtitle, coordinate: nil, completion: c)
        }
        results = hits
        message = hits.isEmpty ? "没搜到这个地名，换个写法试试" : nil
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        loading = false
        message = "搜索服务暂时不可用，稍后再试"
    }

    /// 联想里只有文字，点中后再去取坐标
    func resolve(_ hit: PlaceHit, done: @escaping (CLLocationCoordinate2D, String) -> Void) {
        if let c = hit.coordinate {
            done(c, hit.name)
            return
        }
        guard let completion = hit.completion else { return }

        resolvingID = hit.id
        let request = MKLocalSearch.Request(completion: completion)
        let search = MKLocalSearch(request: request)
        resolveSearch = search
        search.start { [weak self] response, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.resolvingID = nil
                guard let item = response?.mapItems.first else {
                    self.message = "这个地点取不到坐标，换一个试试"
                    return
                }
                done(item.placemark.coordinate, item.name ?? hit.name)
            }
        }
    }
}

struct AddressSearchView: View {
    let around: CLLocationCoordinate2D
    var onPick: (CLLocationCoordinate2D, String) -> Void

    @Environment(\.presentationMode) private var presentation
    @StateObject private var model = SearchModel()
    @State private var text = ""

    var body: some View {
        NavigationView {
            VStack(spacing: 12) {
                searchBar

                if model.loading {
                    HStack(spacing: 8) {
                        ProgressView().scaleEffect(0.8)
                        Text("正在联想…")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.textDim)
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

                Spacer(minLength: 0)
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
            .onAppear { model.configure(around: around) }
        }
        .navigationViewStyle(StackNavigationViewStyle())
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Theme.textFaint)

            TextField("搜地名或地址", text: $text)
                .font(.system(size: 13.5))
                .foregroundColor(Theme.text)
                .submitLabel(.search)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .onChange(of: text) { value in
                    model.typed(value)
                }

            if !text.isEmpty {
                Button {
                    text = ""
                    model.typed("")
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.textFaint)
                }
                .buttonStyle(.plain)
            }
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
            Text("输入一个字就开始联想，点结果直接把落点移过去")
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
                        model.resolve(hit) { coordinate, name in
                            onPick(coordinate, name)
                            presentation.wrappedValue.dismiss()
                        }
                    } label: {
                        row(hit)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func row(_ hit: PlaceHit) -> some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Theme.accent.opacity(0.10)).frame(width: 32, height: 32)
                if model.resolvingID == hit.id {
                    ProgressView().scaleEffect(0.6)
                } else {
                    Image(systemName: "mappin")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.accent)
                }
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

            if let c = hit.coordinate {
                Text(String(format: "%.4f, %.4f", c.latitude, c.longitude))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(Theme.textFaint)
            } else {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Theme.textFaint)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .stroke(Theme.stroke, lineWidth: 1))
    }
}
