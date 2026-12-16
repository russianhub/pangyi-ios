import PangyiCore
import SwiftUI
import UniformTypeIdentifiers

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
    @State private var backupJSON = "{}"
    @State private var showingImporter = false
    @State private var pendingImportPreview: LocalBackupImportPreview?
    @State private var statusMessage: String?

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

                    HStack(spacing: 10) {
                        ShareLink(item: backupJSON, preview: SharePreview("pangyi-local-backup.json")) {
                            Label(ru ? "Экспорт JSON" : "导出本机备份", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            showingImporter = true
                        } label: {
                            Label(ru ? "Импорт JSON" : "导入合并备份", systemImage: "square.and.arrow.down")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }

                    if let statusMessage {
                        Text(statusMessage)
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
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
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            handleImport(result)
        }
        .confirmationDialog(
            ru ? "Подтвердить импорт резервной копии" : "确认导入并合并备份",
            isPresented: Binding(
                get: { pendingImportPreview != nil },
                set: { if !$0 { pendingImportPreview = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let preview = pendingImportPreview {
                Button(ru ? "Объединить сейчас" : "确认合并到本机") {
                    confirmImport(preview)
                }
            }
            Button(ru ? "Отмена" : "取消", role: .cancel) {
                pendingImportPreview = nil
            }
        } message: {
            if let preview = pendingImportPreview {
                Text(
                    ru
                        ? "Схема v\(preview.schemaVersion): новых записей — \(preview.newItemsCount)，уже есть — \(preview.existingItemsCount)，новых дней — \(preview.newCheckInDaysCount)，новых заметок — \(preview.newNotesCount)。"
                        : "备份版本 v\(preview.schemaVersion)：新增收藏 \(preview.newItemsCount) 条，已存在 \(preview.existingItemsCount) 条，新增打卡 \(preview.newCheckInDaysCount) 天，新增笔记 \(preview.newNotesCount) 条。仅增量合并，不覆盖未冲突的本机记录。"
                )
            }
        }
        .onAppear(perform: refresh)
    }

    private func refresh() {
        let items = store.allItems()
        let dates = StudyRecordsEngine.loadCheckInDates()
        summary = LocalBackupSummary.make(items: items, checkInDates: dates)
        backupJSON = LocalBackupBundle.exportCurrent(items: items).encodedJSON()
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey])
            if let fileSize = values?.fileSize, fileSize > LocalBackupBundle.maxBackupBytes {
                throw LocalBackupValidationError.fileTooLarge(fileSize)
            }
            let data = try Data(contentsOf: url)
            let bundle = try LocalBackupBundle.decodeValidated(from: data)
            pendingImportPreview = LocalCommunityEngine.previewBackup(bundle, against: store)
        } catch LocalBackupValidationError.fileTooLarge {
            statusMessage = ru ? "Файл слишком большой (лимит 2 МБ)." : "备份文件过大（超过 2 MB 上限），未修改本机数据。"
        } catch LocalBackupValidationError.unsupportedSchemaVersion(let ver) {
            statusMessage = ru ? "Неподдерживаемая версия схемы v\(ver)." : "不支持的未来备份版本 v\(ver)，未修改本机数据。"
        } catch {
            statusMessage = ru ? "Не удалось прочитать файл резервной копии." : "备份文件校验失败或格式无效，未修改本机数据。"
        }
    }

    private func confirmImport(_ preview: LocalBackupImportPreview) {
        let beforeCount = store.allItems().count
        LocalCommunityEngine.restoreBackup(preview.bundle, into: store)
        let addedItems = max(0, store.allItems().count - beforeCount)
        pendingImportPreview = nil
        refresh()
        statusMessage = ru
            ? "Импорт завершён (схема v\(preview.schemaVersion)): добавлено записей — \(addedItems). Прогресс и история объединены."
            : "已离线合并备份（v\(preview.schemaVersion)）：新增收藏 \(addedItems) 条，打卡、语法/词书进度与查词历史已去重合并。"
    }
}

struct LocalRankingDemoView: View {
    let ru: Bool
    let store: StudyRepository

    @State private var entries: [LocalRankingMilestone] = []
    @State private var weekTotal: Int = 0

    var body: some View {
        List {
            Section {
                LocalOnlyBanner(ru: ru)
                HStack {
                    Text(ru ? "Учебных сессий на этой неделе (локально)" : "本周本机学习次数")
                        .font(.subheadline)
                    Spacer()
                    Text(ru ? "\(weekTotal)" : "\(weekTotal) 次")
                        .font(.subheadline.bold().monospacedDigit())
                        .foregroundStyle(Color("PangyiAccent"))
                }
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
            weekTotal = StudyRecordsEngine.currentWeekTotal(activity: StudyRecordsEngine.loadDailyStudyActivity())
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
    @State private var completedTaskIDs: Set<String> = LocalTeamTasksStore.loadCompletedIDs()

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
                        let teamTasks = LocalTeamTasksStore.defaultTasks(for: team.id)
                        let doneTaskCount = teamTasks.filter { completedTaskIDs.contains($0.id) }.count
                        HStack {
                            Text(team.name).font(.headline)
                            Text(ru ? "Готово \(doneTaskCount)/3" : "已完成 \(doneTaskCount)/3")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(doneTaskCount == 3 ? Color.green.opacity(0.2) : Color.secondary.opacity(0.14), in: Capsule())
                                .foregroundStyle(doneTaskCount == 3 ? .green : .secondary)
                            Spacer()
                            Text("\(min(savedCount, team.targetWords))/\(team.targetWords)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        ProgressView(value: Double(min(savedCount, team.targetWords)), total: Double(max(team.targetWords, 1)))
                        Text(team.noteZh).font(.caption).foregroundStyle(.secondary)
                        let tasks = LocalTeamTasksStore.defaultTasks(for: team.id)
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(tasks) { task in
                                let done = completedTaskIDs.contains(task.id)
                                Button {
                                    completedTaskIDs = LocalTeamTasksStore.toggle(taskID: task.id)
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(done ? .green : .secondary)
                                        Text(ru ? task.titleRu : task.titleZh)
                                            .font(.caption)
                                            .foregroundStyle(.primary)
                                            .strikethrough(done, color: .secondary)
                                        Spacer()
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.top, 4)
                    }
                    .padding(.vertical, 4)
                }
                .onDelete { offsets in
                    teams.remove(atOffsets: offsets)
                    LocalCommunityEngine.saveLocalTeams(teams)
                }
            }
        }
        .navigationTitle(ru ? "Группы (локально)" : "组队学习（本机演示）")
        .accessibilityIdentifier("screen.teams")
        .onAppear {
            teams = LocalCommunityEngine.loadLocalTeams()
            savedCount = store.allItems().count
            completedTaskIDs = LocalTeamTasksStore.loadCompletedIDs()
        }
    }
}
