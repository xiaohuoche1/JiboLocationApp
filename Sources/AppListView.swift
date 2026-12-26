import SwiftUI

struct AppListView: View {
    @EnvironmentObject private var store: Store

    @State private var query = ""
    @State private var filter = Filter.all
    @State private var includeSystem = false

    enum Filter: Equatable { case all, selected, favorite }

    private var source: [InstalledApp] {
        includeSystem ? store.installedApps : store.userApps
    }

    private var filtered: [InstalledApp] {
        var list = source
        switch filter {
        case .all:      break
        case .selected: list = list.filter { store.isOn($0.id) }
        case .favorite: list = list.filter { store.isFavorite($0.id) }
        }

        let q = query.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            list = list.filter {
                $0.name.localizedCaseInsensitiveContains(q)
                    || $0.id.localizedCaseInsensitiveContains(q)
            }
        }

        // 收藏的排在最前，其余按名称
        return list.sorted { a, b in
            let fa = store.isFavorite(a.id), fb = store.isFavorite(b.id)
            if fa != fb { return fa }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {

                header
                searchBar
                chips

                if store.scanning && store.installedApps.isEmpty {
                    loadingCard
                } else if filtered.isEmpty {
                    emptyCard
                } else {
                    listBody
                }

                footer
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 96)
        }
        .background(Theme.bg.ignoresSafeArea())
        .onAppear { store.scanAppsIfNeeded() }
    }

    // MARK: - 头部

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("应用选择")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Theme.text)
                Text("勾选才生效 · 星标收藏常用应用")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.textFaint)
            }
            Spacer()
            Text("已选 \(store.enabledCount)")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Theme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.accent.opacity(0.10)))
        }
        .padding(.bottom, 2)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Theme.textFaint)
            TextField("搜应用名或 bundle id", text: $query)
                .font(.system(size: 13.5))
                .foregroundColor(Theme.text)
                .textInputAutocapitalization(.never)
                .disableAutocorrection(true)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.textFaint)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
    }

    private var chips: some View {
        HStack(spacing: 7) {
            chip(title: "全部", on: filter == .all) { filter = .all }
            chip(title: "已选 \(store.enabledCount)", on: filter == .selected) { filter = .selected }
            chip(title: "收藏 \(store.favorites.count)", on: filter == .favorite) { filter = .favorite }
            chip(title: "含系统", on: includeSystem) { includeSystem.toggle() }
            Spacer(minLength: 0)
        }
    }

    private func chip(title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: on ? .semibold : .medium))
                .foregroundColor(on ? Theme.accent : Theme.textDim)
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background(Capsule().fill(on ? Theme.accent.opacity(0.12) : Color.white))
                .overlay(Capsule().stroke(on ? Color.clear : Theme.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var listBody: some View {
        LazyVStack(spacing: 8) {
            ForEach(filtered) { app in
                AppRow(app: app,
                       on: store.isOn(app.id),
                       favorite: store.isFavorite(app.id),
                       onStar: {
                           withAnimation(.easeInOut(duration: 0.15)) {
                               store.toggleFavorite(app.id)
                           }
                       },
                       action: {
                           withAnimation(.easeInOut(duration: 0.15)) {
                               store.toggle(app.id)
                           }
                       })
            }
        }
    }

    private var loadingCard: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("正在扫描已安装的应用…")
                .font(.system(size: 13))
                .foregroundColor(Theme.textDim)
            Spacer()
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: emptyIcon)
                .font(.system(size: 26, weight: .light))
                .foregroundColor(Theme.textFaint)
            Text(emptyTitle)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundColor(Theme.textDim)
            Text(emptyDetail)
                .font(.system(size: 11))
                .foregroundColor(Theme.textFaint)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .padding(.horizontal, 18)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
    }

    private var emptyIcon: String {
        if store.appScanFailed { return "exclamationmark.triangle" }
        if filter == .favorite { return "star" }
        return "magnifyingglass"
    }

    private var emptyTitle: String {
        if store.appScanFailed { return "没扫到应用" }
        if filter == .favorite { return "还没有收藏" }
        return "没有匹配的应用"
    }

    private var emptyDetail: String {
        if store.appScanFailed {
            return "请确认已用巨魔安装并授予平台权限，然后点下面的「重新扫描」"
        }
        if filter == .favorite {
            return "点应用右侧的 ☆ 就能收藏，收藏的会排在列表最前面"
        }
        return "换个关键词，或把筛选切回「全部」"
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text(store.scanning
                 ? "扫描中…"
                 : "共 \(store.installedApps.count) 个应用 · 收藏 \(store.favorites.count)")
                .font(.system(size: 10.5))
                .foregroundColor(Theme.textFaint)
            Spacer()
            Button("全选") { store.selectAll(filtered) }
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Theme.textDim)
            Button("清空") { store.clearAll() }
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Theme.textDim)
            Button {
                store.rescanApps()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.clockwise")
                    Text("重新扫描")
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Theme.accent)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
        .padding(.top, 2)
    }
}

struct AppRow: View {
    let app: InstalledApp
    let on: Bool
    let favorite: Bool
    let onStar: () -> Void
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: action) {
                HStack(spacing: 12) {
                    AppGlyph(app: app)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.name)
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundColor(Theme.text)
                            .lineLimit(1)
                        Text(app.id)
                            .font(.system(size: 9.5))
                            .foregroundColor(Theme.textFaint)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer(minLength: 6)
                    CheckMark(on: on)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onStar) {
                Image(systemName: favorite ? "star.fill" : "star")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(favorite ? Theme.warn : Theme.textFaint.opacity(0.9))
                    .frame(width: 30, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(on ? Theme.accent.opacity(0.35) : Theme.stroke, lineWidth: 1)
        )
    }
}

struct AppGlyph: View {
    let app: InstalledApp

    var body: some View {
        ZStack {
            if let img = AppIconCache.shared.image(path: app.iconPath) {
                Image(uiImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.accentAlt, Theme.accent],
                                         startPoint: .top, endPoint: .bottom))
                Text(app.initial)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
            }
        }
        .frame(width: 38, height: 38)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.black.opacity(0.06), lineWidth: 0.8)
        )
    }
}

struct CheckMark: View {
    let on: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(on ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Theme.field))
                .frame(width: 23, height: 23)
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .stroke(on ? Color.clear : Theme.strokeStrong, lineWidth: 1.2)
                .frame(width: 23, height: 23)
            if on {
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .heavy))
                    .foregroundColor(.white)
            }
        }
    }
}
