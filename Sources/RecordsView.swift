import SwiftUI

struct RecordsView: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {

                header

                if store.records.isEmpty {
                    emptyState
                } else {
                    GlassCard(padding: 0) {
                        VStack(spacing: 0) {
                            ForEach(Array(store.records.indices), id: \.self) { i in
                                let entry = store.records[i]
                                RecordRow(entry: entry,
                                          isCurrent: abs(entry.lat - store.latitude) < 1e-7
                                                      && abs(entry.lng - store.longitude) < 1e-7
                                                      && store.power) {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        store.toggleRecord(entry)
                                    }
                                } onDelete: {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        store.deleteRecord(entry)
                                    }
                                }
                                if i < store.records.count - 1 {
                                    Rectangle()
                                        .fill(Theme.stroke)
                                        .frame(height: 1)
                                        .padding(.leading, 14)
                                }
                            }
                        }
                    }
                }

                Text("点一条记录立刻定位过去；再点一次同一条就关掉。最近保存的 30 条会留在这里。")
                    .font(.system(size: 10.5))
                    .foregroundColor(Theme.textFaint)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 96)
        }
        .background(Theme.bg.ignoresSafeArea())
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("定位记录")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Theme.text)
                Text("共 \(store.records.count) 条落点")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.textFaint)
            }
            Spacer()
            if !store.records.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { store.clearRecords() }
                } label: {
                    Text("清空")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Theme.textDim)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Capsule().fill(Color.white))
                        .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, 2)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "mappin.slash")
                .font(.system(size: 30, weight: .light))
                .foregroundColor(Theme.textFaint)
            Text("还没有落点记录")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Theme.textDim)
            Text("在「虚拟定位」里保存一次坐标就会出现在这里")
                .font(.system(size: 11.5))
                .foregroundColor(Theme.textFaint)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .fill(Color.white)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
    }
}

struct RecordRow: View {
    let entry: RecordEntry
    let isCurrent: Bool
    let onUse: () -> Void
    let onDelete: () -> Void

    var body: some View {
        content
            .contentShape(Rectangle())
            .onTapGesture(perform: onUse)
    }

    private var content: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(isCurrent ? Theme.accent.opacity(0.12) : Theme.field)
                    .frame(width: 36, height: 36)
                Image(systemName: isCurrent ? "location.fill" : "mappin")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(isCurrent ? Theme.accent : Theme.textDim)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.name.isEmpty ? entry.coordText : "备注：\(entry.name)")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                    if isCurrent {
                        Text("当前")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundColor(Theme.accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.accent.opacity(0.12)))
                    }
                }
                Text(entry.lngLatText)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(Theme.textFaint)
                Text(entry.timeText)
                    .font(.system(size: 10))
                    .foregroundColor(Theme.textFaint.opacity(0.9))
            }

            Spacer(minLength: 6)

            Text(isCurrent ? "已开启" : "定位")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(isCurrent ? .white : Theme.accent)
                .padding(.horizontal, 11)
                .frame(height: 28)
                .background(Capsule().fill(isCurrent ? Theme.accent : Theme.accent.opacity(0.10)))

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Theme.textFaint)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
