import SwiftUI

enum RootTab: Int, CaseIterable {
    case locate, apps, mine

    var title: String {
        switch self {
        case .locate: return "定位"
        case .apps:   return "应用选择"
        case .mine:   return "我的"
        }
    }

    var icon: String {
        switch self {
        case .locate: return "location.north.fill"
        case .apps:   return "square.grid.2x2.fill"
        case .mine:   return "person.fill"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: Store
    @State private var tab: RootTab = .locate

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.bg.ignoresSafeArea()
            Backdrop().ignoresSafeArea()

            Group {
                switch tab {
                case .locate: LocationView()
                case .apps:   AppListView()
                case .mine:   MineView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            TabBar(selection: $tab)
                .padding(.horizontal, 26)
                .padding(.bottom, 8)
        }
        .overlay(alignment: .bottom) {
            if let text = store.toast {
                ToastBanner(text: text)
                    .padding(.bottom, 92)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.toast)
    }
}

struct Backdrop: View {
    var body: some View {
        ZStack {
            RadialGradient(colors: [Theme.accent.opacity(0.16), Color.clear],
                           center: UnitPoint(x: 0.12, y: 0.0),
                           startRadius: 4, endRadius: 420)
            RadialGradient(colors: [Theme.accentAlt.opacity(0.13), Color.clear],
                           center: UnitPoint(x: 1.0, y: 0.26),
                           startRadius: 4, endRadius: 400)
            RadialGradient(colors: [Theme.accent.opacity(0.07), Color.clear],
                           center: UnitPoint(x: 0.5, y: 1.02),
                           startRadius: 4, endRadius: 360)
        }
        .blur(radius: 18)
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
            Capsule(style: .continuous)
                .fill(Theme.cardTop.opacity(0.94))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.55), radius: 22, x: 0, y: 10)
    }

    private func itemView(_ item: RootTab) -> some View {
        let on = selection == item
        return Button {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
                selection = item
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: item.icon)
                    .font(.system(size: 15, weight: .bold))
                if on {
                    Text(item.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .fixedSize()
                }
            }
            .foregroundColor(on ? Theme.bg : Theme.textDim)
            .padding(.horizontal, on ? 15 : 14)
            .frame(height: 42)
            .background(
                Capsule(style: .continuous)
                    .fill(on ? AnyShapeStyle(Theme.accentGradient)
                              : AnyShapeStyle(Color.clear))
            )
            .frame(maxWidth: .infinity)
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
            .foregroundColor(Theme.text)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Capsule().fill(Theme.cardTop))
            .overlay(Capsule().stroke(Theme.strokeStrong, lineWidth: 1))
            .shadow(color: Color.black.opacity(0.4), radius: 14, y: 6)
    }
}
