import SwiftUI

enum RootTab: Int, CaseIterable {
    case locate, apps, records, mine

    var title: String {
        switch self {
        case .locate:  return "虚拟定位"
        case .apps:    return "应用选择"
        case .records: return "定位记录"
        case .mine:    return "我的"
        }
    }

    var icon: String {
        switch self {
        case .locate:  return "location.north.fill"
        case .apps:    return "square.grid.2x2.fill"
        case .records: return "doc.text.fill"
        case .mine:    return "person.fill"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: Store
    @State private var tab: RootTab = .locate

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.bg.ignoresSafeArea()

            Group {
                switch tab {
                case .locate:  LocateView()
                case .apps:    AppListView()
                case .records: RecordsView()
                case .mine:    MineView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            TabBar(selection: $tab)
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
        }
        .overlay(alignment: .bottom) {
            if let text = store.toast {
                ToastBanner(text: text)
                    .padding(.bottom, 96)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: store.toast)
    }
}

struct TabBar: View {
    @Binding var selection: RootTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(RootTab.allCases, id: \.self) { item in
                itemView(item)
            }
        }
        .padding(5)
        .background(
            ZStack {
                Capsule(style: .continuous).fill(.ultraThinMaterial)
                Capsule(style: .continuous).fill(Color.white.opacity(0.72))
            }
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(Color.white.opacity(0.9), lineWidth: 1)
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
        .shadow(color: Color(hex: 0x0B2A4A, alpha: 0.16), radius: 22, x: 0, y: 10)
    }

    private func itemView(_ item: RootTab) -> some View {
        let on = selection == item
        return Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                selection = item
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: item.icon)
                    .font(.system(size: on ? 18 : 16.5, weight: .semibold))
                    .scaleEffect(on ? 1.04 : 1)
                Text(item.title)
                    .font(.system(size: 10, weight: .medium))
                    .fixedSize()
            }
            .foregroundColor(on ? Theme.accent : Theme.textDim.opacity(0.85))
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(
                Capsule(style: .continuous)
                    .fill(on ? Theme.accent.opacity(0.10) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ToastBanner: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color(hex: 0x11161D, alpha: 0.88)))
            .shadow(color: Color.black.opacity(0.18), radius: 12, y: 6)
    }
}
