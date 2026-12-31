import SwiftUI
import PangyiCore

@MainActor
final class MuseumGuideViewModel: ObservableObject {
    @Published private(set) var snapshot: MuseumGuideSnapshot
    private let store: MuseumGuideStore

    init(store: MuseumGuideStore? = nil) {
        if let store {
            self.store = store
        } else {
            let env = ProcessInfo.processInfo.environment
            let suiteName = env["PANGYI_UI_TEST_MUSEUM_SUITE"]
            let defaults: UserDefaults
            if let suiteName, !suiteName.isEmpty, let isolated = UserDefaults(suiteName: suiteName) {
                defaults = isolated
            } else {
                defaults = .standard
            }
            if env["PANGYI_UI_TEST_RESET_MUSEUM"] == "1" {
                defaults.removeObject(forKey: MuseumGuideStore.storageKey)
            }
            self.store = MuseumGuideStore(defaults: defaults)
        }
        self.snapshot = self.store.snapshot
    }

    var exhibition: MuseumExhibition { store.exhibition }
    var orderedHalls: [MuseumHall] { store.orderedHalls }
    var activeTourHalls: [MuseumHall] { store.activeTourHalls }
    var currentHall: MuseumHall? { store.currentHall }
    var orderedFavorites: [MuseumFavoriteViewItem] { store.orderedFavoriteEntries }

    func isHallClosed(_ hallID: String) -> Bool { store.isHallClosed(hallID) }
    func isFavorited(_ exhibitID: String) -> Bool { store.isFavorited(exhibitID) }

    func toggleFavorite(_ exhibitID: String) {
        store.toggleFavorite(exhibitID)
        snapshot = store.snapshot
    }

    func toggleHallClosed(_ hallID: String) {
        store.setHallClosed(hallID, closed: !store.isHallClosed(hallID))
        snapshot = store.snapshot
    }

    func selectHall(_ hallID: String) {
        store.selectHall(hallID)
        snapshot = store.snapshot
    }

    func advanceToNextOpenHall() {
        _ = store.advanceToNextOpenHall()
        snapshot = store.snapshot
    }
}

struct MuseumGuideView: View {
    let ru: Bool
    @StateObject private var vm = MuseumGuideViewModel()
    @State private var selectedTab: Int = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(ru ? vm.exhibition.titleRu : vm.exhibition.titleZh)
                        .font(.title3.bold())
                    Text(ru ? "Офлайн-маршрут по 3 залам · избранные таблички сохраняются при закрытии зала" : "离线三厅导览 · 闭馆展厅自动跳过，已收藏展签仍可按收藏顺序回看俄文原文与展厅")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Picker("", selection: $selectedTab) {
                    Text(ru ? "Маршрут (\(vm.activeTourHalls.count))" : "展厅导览（\(vm.activeTourHalls.count) 厅开放）").tag(0)
                    Text(ru ? "Избранное (\(vm.orderedFavorites.count))" : "收藏展签（\(vm.orderedFavorites.count)）").tag(1)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("museum.tabPicker")

                if selectedTab == 0 {
                    tourTab
                } else {
                    favoritesTab
                }
            }
            .padding(16)
        }
        .navigationTitle(ru ? "Гид по музею" : "博物馆离线导览")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var tourTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text(ru ? "Статус залов (нажмите, чтобы закрыть/открыть)" : "展厅开放状态（可模拟临时闭馆）")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                ForEach(vm.orderedHalls) { hall in
                    let closed = vm.isHallClosed(hall.id)
                    HStack {
                        Button {
                            if !closed { vm.selectHall(hall.id) }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: closed ? "lock.fill" : (vm.currentHall?.id == hall.id ? "location.fill" : "building.columns"))
                                    .foregroundStyle(closed ? .secondary : Color("PangyiAccent"))
                                Text(ru ? hall.titleRu : hall.titleZh)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(closed ? .secondary : .primary)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(closed)

                        Spacer()

                        Button {
                            vm.toggleHallClosed(hall.id)
                        } label: {
                            Text(closed ? (ru ? "Открыть" : "重新开放") : (ru ? "Закрыть зал" : "关闭此厅"))
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(closed ? Color.orange.opacity(0.18) : Color.secondary.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("museum.toggleClose.\(hall.id)")
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemGroupedBackground)))
                }
            }

            if let hall = vm.currentHall {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ru ? hall.titleRu : hall.titleZh)
                                .font(.headline)
                                .accessibilityIdentifier("museum.currentHallTitle")
                            Text(ru ? hall.summaryRu : hall.summaryZh)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            vm.advanceToNextOpenHall()
                        } label: {
                            Label(ru ? "Следующий зал" : "下一展厅", systemImage: "arrow.right.circle.fill")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("museum.nextHall")
                    }

                    ForEach(hall.exhibits) { exhibit in
                        let fav = vm.isFavorited(exhibit.id)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("\(exhibit.code) · \(exhibit.titleZh)")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Button {
                                    vm.toggleFavorite(exhibit.id)
                                } label: {
                                    Image(systemName: fav ? "star.fill" : "star")
                                        .foregroundStyle(fav ? .orange : .secondary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("museum.fav.\(exhibit.id)")
                            }
                            Text(exhibit.labelRu)
                                .font(.body)
                            Text(exhibit.labelZh)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemGroupedBackground)))
                    }
                }
            }
        }
    }

    private var favoritesTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            if vm.orderedFavorites.isEmpty {
                Text(ru ? "Нет избранных экспонатов. Добавьте их во вкладке «Маршрут»." : "暂无收藏展签，请先在「展厅导览」中收藏任意展品。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 24)
            } else {
                ForEach(vm.orderedFavorites) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("#\(item.favoriteOrder) · \(ru ? item.hallTitleRu : item.hallTitleZh)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color("PangyiAccent"))
                                .accessibilityIdentifier("museum.favoriteHeader.\(item.exhibit.id)")
                            Spacer()
                            if item.isHallClosed {
                                Text(ru ? "Зал закрыт · доступно" : "展厅已闭馆 · 仍可回看")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(Color.orange.opacity(0.18)))
                                    .foregroundStyle(.orange)
                            }
                        }
                        Text(item.exhibit.titleZh)
                            .font(.subheadline.weight(.semibold))
                        Text(item.exhibit.labelRu)
                            .font(.body)
                            .accessibilityIdentifier("museum.favoriteRu.\(item.exhibit.id)")
                        Text(item.exhibit.labelZh)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemGroupedBackground)))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("museum.favoriteCard.\(item.exhibit.id)")
                }
            }
        }
    }
}
