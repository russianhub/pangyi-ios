import PangyiCore
import SwiftUI

private struct LocalOnlyBanner: View {
    let ru: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "iphone.slash")
                .foregroundStyle(.orange)
            Text(ru ? LocalCommunityEngine.offlineNoticeRu : LocalCommunityEngine.offlineNoticeZh)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct LocalSyncDemoView: View {
    let ru: Bool
    let store: StudyRepository

    @State private var summary = LocalBackupSummary(deviceOnly: true, savedItemsCount: 0, checkInDaysCount: 0, generatedAtISO: "")

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                LocalOnlyBanner(ru: ru)

                VStack(alignment: .leading, spacing: 8) {
                    Text(ru ? "Локальный снимок данных" : "本机数据快照（仅演示，不上传）")
                        .font(.headline)
                    HStack {
                        Text(ru ? "Избранные записи" : "本机收藏条目")
                        Spacer()
                        Text("\(summary.savedItemsCount)").bold().monospacedDigit()
                    }
                    HStack {
                        Text(ru ? "Дней с отметкой" : "本机打卡天数")
                        Spacer()
                        Text("\(summary.checkInDaysCount)").bold().monospacedDigit()
                    }
                    Button {
                        refresh()
                    } label: {
                        Label(ru ? "Обновить локальный снимок" : "刷新本机快照", systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding()
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 6) {
                    Text(ru ? "JSON-снимок (только на устройстве)" : "本地 JSON 快照预览")
                        .font(.subheadline.bold())
                    Text(summary.encodedJSON())
                        .font(.system(.caption2, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding()
        }
        .navigationTitle(ru ? "Синхронизация (локально)" : "多端同步（本机演示）")
        .accessibilityIdentifier("screen.sync")
        .onAppear(perform: refresh)
    }

    private func refresh() {
        summary = LocalBackupSummary.make(
            items: store.allItems(),
            checkInDates: StudyRecordsEngine.loadCheckInDates()
        )
    }
}

struct LocalRankingDemoView: View {
    let ru: Bool
    let store: StudyRepository

    @State private var entries: [LocalRankingMilestone] = []

    var body: some View {
        List {
            Section {
                LocalOnlyBanner(ru: ru)
            }
            Section(ru ? "Локальное сравнение с целями" : "本机目标档位对照（无联网榜单）") {
                ForEach(entries) { entry in
                    HStack {
                        Text(entry.rankLabel)
                            .font(.headline.monospacedDigit())
                            .frame(width: 34, alignment: .leading)
                            .foregroundStyle(entry.isCurrentUser ? .blue : .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.titleZh)
                                .font(.subheadline.weight(entry.isCurrentUser ? .bold : .regular))
                            if entry.isCurrentUser {
                                Text(ru ? "Рассчитано из локального прогресса" : "按本机收藏与打卡实时折算")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text("\(entry.score) 分")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(entry.isCurrentUser ? .blue : .secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle(ru ? "Рейтинг (локально)" : "学习排行（本机演示）")
        .accessibilityIdentifier("screen.ranking")
        .onAppear {
            entries = LocalCommunityEngine.buildLocalRanking(
                items: store.allItems(),
                checkInDates: StudyRecordsEngine.loadCheckInDates()
            )
        }
    }
}

struct LocalTeamsDemoView: View {
    let ru: Bool
    let store: StudyRepository

    @State private var teams: [LocalTeamGoal] = []
    @State private var newTeamName = ""
    @State private var newTarget = 50
    @State private var savedCount = 0

    var body: some View {
        List {
            Section {
                LocalOnlyBanner(ru: ru)
            }

            Section(ru ? "Создать локальную группу" : "新建本机学习目标组（不生成邀请链接）") {
                TextField(ru ? "Название группы" : "输入本机小组名称", text: $newTeamName)
                Stepper(ru ? "Цель: \(newTarget) слов" : "目标词量：\(newTarget) 词", value: $newTarget, in: 10...500, step: 10)
                Button {
                    let trimmed = newTeamName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    let team = LocalTeamGoal(
                        id: "local-team-\(UUID().uuidString.prefix(8))",
                        name: trimmed,
                        targetWords: newTarget,
                        noteZh: "仅存于本机演示，不上传服务器。"
                    )
                    teams.insert(team, at: 0)
                    LocalCommunityEngine.saveLocalTeams(teams)
                    newTeamName = ""
                } label: {
                    Label(ru ? "Сохранить локально" : "保存到本机列表", systemImage: "plus.circle.fill")
                }
                .disabled(newTeamName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            Section(ru ? "Мои локальные группы" : "本机小组列表") {
                ForEach(teams) { team in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(team.name).font(.headline)
                            Spacer()
                            Text("\(min(savedCount, team.targetWords))/\(team.targetWords)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        ProgressView(value: Double(min(savedCount, team.targetWords)), total: Double(max(team.targetWords, 1)))
                        Text(team.noteZh).font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .navigationTitle(ru ? "Группы (локально)" : "组队学习（本机演示）")
        .accessibilityIdentifier("screen.teams")
        .onAppear {
            teams = LocalCommunityEngine.loadLocalTeams()
            savedCount = store.allItems().count
        }
    }
}
