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
    @State private var statusIsError: Bool = false
    @State private var cloudToken: String = AuthSessionStore.loadCloudToken() ?? ""
    @State private var cloudUsername: String = UserDefaults.standard.string(forKey: "pangyi.cloud.username") ?? ""
    @State private var cloudUserId: String = UserDefaults.standard.string(forKey: "pangyi.cloud.userId") ?? ""
    @State private var syncAuthorized: Bool = CrossPlatformSyncAuthStore.isAuthorized()
    @State private var syncRevision: Int = CrossPlatformSyncAuthStore.revision()
    @State private var lastSyncedUserId: String = CrossPlatformSyncAuthStore.lastSyncedUserId()
    @State private var isCloudBusy: Bool = false

    private static let syncCloudBaseURL: URL? = URL(string: "https://pangyi-ios-api.knm376870.workers.dev")
    private var syncApi: APIClient { APIClient(baseURL: Self.syncCloudBaseURL) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(ru ? "Облачная синхронизация (iOS + Android)" : "旁译云端同步（iOS / Android 互通）")
                        .font(.headline)
                    if cloudToken.isEmpty {
                        Text(ru ? "Войдите в аккаунт на экране рейтинга, чтобы включить облачное сохранение." : "请先在「排行榜」页面登录旁译云账号，即可一键上传/拉取云端备份。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(ru ? "Аккаунт: @\(cloudUsername) · Sync v2 (rev \(syncRevision))" : "已登录账号：@\(cloudUsername) · Sync v2（版本 #\(syncRevision)）")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if !lastSyncedUserId.isEmpty && !cloudUserId.isEmpty && lastSyncedUserId != cloudUserId {
                            Text(ru ? "Обнаружена смена аккаунта: сначала проверьте или загрузите данные нового аккаунта." : "检测到已切换云端账号：本机数据来自另一账号，首次同步将自动重设版本号并增量合并。")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                        }
                        Toggle(isOn: Binding(
                            get: { syncAuthorized },
                            set: { newVal in
                                syncAuthorized = newVal
                                CrossPlatformSyncAuthStore.setAuthorized(newVal)
                            }
                        )) {
                            Text(ru ? "Разрешить облачную синхронизацию (8 категорий данных)" : "我已明确授权跨端云同步（生词/例句/词书/复习/错题/阅读/打卡/目标）")
                                .font(.caption)
                        }
                        Button {
                            Task { await smartTwoWaySync() }
                        } label: {
                            Label(ru ? "Умная синхронизация (iOS ↔ Android)" : "一键智能双向同步（合并 + 备份 + 排行）", systemImage: "arrow.triangle.2.circlepath.icloud")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isCloudBusy || !syncAuthorized)

                        HStack(spacing: 10) {
                            Button {
                                Task { await pushToCloud() }
                            } label: {
                                Label(ru ? "В облако" : "仅上传备份", systemImage: "icloud.and.arrow.up")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .disabled(isCloudBusy || !syncAuthorized)

                            Button {
                                Task { await pullFromCloud() }
                            } label: {
                                Label(ru ? "Из облака" : "仅拉取合并", systemImage: "icloud.and.arrow.down")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .disabled(isCloudBusy || !syncAuthorized)
                        }
                    }
                }
                .padding()
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))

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
                            .foregroundStyle(statusIsError ? .red : .green)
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
                        ? "Схема v\(preview.schemaVersion): новых записей — \(preview.newItemsCount), уже есть — \(preview.existingItemsCount), новых дней — \(preview.newCheckInDaysCount), новых заметок — \(preview.newNotesCount)."
                        : "备份版本 v\(preview.schemaVersion)：新增收藏 \(preview.newItemsCount) 条，已存在 \(preview.existingItemsCount) 条，新增打卡 \(preview.newCheckInDaysCount) 天，新增笔记 \(preview.newNotesCount) 条。仅增量合并，不覆盖未冲突的本机记录。"
                )
            }
        }
        .onAppear(perform: refresh)
    }

    private func refresh() {
        cloudToken = AuthSessionStore.loadCloudToken() ?? ""
        cloudUsername = UserDefaults.standard.string(forKey: "pangyi.cloud.username") ?? ""
        cloudUserId = UserDefaults.standard.string(forKey: "pangyi.cloud.userId") ?? ""
        syncAuthorized = CrossPlatformSyncAuthStore.isAuthorized()
        syncRevision = CrossPlatformSyncAuthStore.revision()
        lastSyncedUserId = CrossPlatformSyncAuthStore.lastSyncedUserId()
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
            statusIsError = true
            statusMessage = ru ? "Файл слишком большой (лимит 2 МБ)." : "备份文件过大（超过 2 MB 上限），未修改本机数据。"
        } catch LocalBackupValidationError.unsupportedSchemaVersion(let ver) {
            statusIsError = true
            statusMessage = ru ? "Неподдерживаемая версия схемы v\(ver)." : "不支持的未来备份版本 v\(ver)，未修改本机数据。"
        } catch {
            statusIsError = true
            statusMessage = ru ? "Не удалось прочитать файл резервной копии." : "备份文件校验失败或格式无效，未修改本机数据。"
        }
    }

    private func confirmImport(_ preview: LocalBackupImportPreview) {
        let beforeCount = store.allItems().count
        LocalCommunityEngine.restoreBackup(preview.bundle, into: store)
        let addedItems = max(0, store.allItems().count - beforeCount)
        pendingImportPreview = nil
        refresh()
        statusIsError = false
        statusMessage = ru
            ? "Импорт завершён (схема v\(preview.schemaVersion)): добавлено записей — \(addedItems). Прогресс и история объединены."
            : "已离线合并备份（v\(preview.schemaVersion)）：新增收藏 \(addedItems) 条，打卡、语法/词书进度与查词历史已去重合并。"
    }

    @MainActor
    private func pushToCloud() async {
        guard let token = ProEntitlementStore.cloudBearerToken(cloudToken), syncAuthorized else { return }
        isCloudBusy = true
        defer { isCloudBusy = false }
        refresh()
        let v2Json = CrossPlatformSyncV2Engine.encodeJSON(CrossPlatformSyncV2Engine.exportCurrent(store: store))
        let baseRev: Int? = (!lastSyncedUserId.isEmpty && lastSyncedUserId != cloudUserId) ? nil : (syncRevision > 0 ? syncRevision : nil)
        let idemKey = "ios-push-\(UUID().uuidString)"
        let devId = CrossPlatformSyncAuthStore.deviceId()
        let nowISO = ISO8601DateFormatter().string(from: Date())
        do {
            let res = try await syncApi.pushSyncSnapshot(
                token: token,
                payloadJson: v2Json,
                schemaVersion: 2,
                platform: "ios",
                baseRevision: baseRev,
                idempotencyKey: idemKey,
                deviceId: devId,
                clientUpdatedAt: nowISO
            )
            if let rev = res.revision {
                syncRevision = rev
                CrossPlatformSyncAuthStore.setRevision(rev)
            }
            if !cloudUserId.isEmpty {
                lastSyncedUserId = cloudUserId
                CrossPlatformSyncAuthStore.setLastSyncedUserId(cloudUserId)
            }
            statusIsError = false
            statusMessage = ru
                ? "Снимок v2 сохранён в облаке (rev \(syncRevision))."
                : "已成功上传 Sync v2 快照至旁译云端（版本 #\(syncRevision) · \(res.updatedAt.prefix(19))）。"
        } catch let conflict as CloudSyncConflictError {
            if let serverPayload = conflict.serverPayloadJson {
                _ = CrossPlatformSyncV2Engine.applyRemoteJSON(serverPayload, into: store)
            }
            syncRevision = conflict.serverRevision
            CrossPlatformSyncAuthStore.setRevision(conflict.serverRevision)
            statusIsError = true
            statusMessage = ru
                ? "Обнаружен конфликт версий (rev \(conflict.serverRevision)), данные объединены. Нажмите «Умная синхронизация»."
                : "检测到云端较新版本（#\(conflict.serverRevision)），已自动合并到本地，请点击「一键智能双向同步」回传。"
        } catch {
            statusIsError = true
            statusMessage = ru
                ? "Ошибка облачного сохранения: проверьте сеть и развертывание Worker."
                : "云端上传失败，请确认网络及 Cloudflare Worker 后端已部署。"
        }
    }

    @MainActor
    private func smartTwoWaySync() async {
        guard let token = ProEntitlementStore.cloudBearerToken(cloudToken), syncAuthorized else { return }
        isCloudBusy = true
        defer { isCloudBusy = false }
        var addedItems = 0
        do {
            let pull = try await syncApi.pullSyncSnapshot(token: token)
            var serverRev = pull.revision ?? 0
            if pull.found, let raw = pull.payloadJson, let data = raw.data(using: .utf8) {
                let beforeCount = store.allItems().count
                if let v2Outcome = CrossPlatformSyncV2Engine.applyRemoteJSON(raw, into: store) {
                    addedItems = v2Outcome.addedItemsCount
                } else if let bundle = try? LocalBackupBundle.decodeValidated(from: data) {
                    LocalCommunityEngine.restoreBackup(bundle, into: store)
                    addedItems = max(0, store.allItems().count - beforeCount)
                } else if let androidBridge = try? JSONDecoder().decode(AndroidBackupBridgePayload.self, from: data) {
                    LocalCommunityEngine.restoreBackup(androidBridge.toLocalBackupBundle(), into: store)
                    addedItems = max(0, store.allItems().count - beforeCount)
                }
            }
            refresh()
            let v2Payload = CrossPlatformSyncV2Engine.encodeJSON(CrossPlatformSyncV2Engine.exportCurrent(store: store))
            let devId = CrossPlatformSyncAuthStore.deviceId()
            let nowISO = ISO8601DateFormatter().string(from: Date())
            let push: CloudSyncPushResponse
            do {
                push = try await syncApi.pushSyncSnapshot(
                    token: token,
                    payloadJson: v2Payload,
                    schemaVersion: 2,
                    platform: "ios",
                    baseRevision: serverRev > 0 ? serverRev : nil,
                    idempotencyKey: "ios-smart-\(UUID().uuidString)",
                    deviceId: devId,
                    clientUpdatedAt: nowISO
                )
            } catch let conflict as CloudSyncConflictError {
                if let srvJson = conflict.serverPayloadJson {
                    _ = CrossPlatformSyncV2Engine.applyRemoteJSON(srvJson, into: store)
                }
                serverRev = conflict.serverRevision
                let retryPayload = CrossPlatformSyncV2Engine.encodeJSON(CrossPlatformSyncV2Engine.exportCurrent(store: store))
                push = try await syncApi.pushSyncSnapshot(
                    token: token,
                    payloadJson: retryPayload,
                    schemaVersion: 2,
                    platform: "ios",
                    baseRevision: serverRev,
                    idempotencyKey: "ios-smart-retry-\(UUID().uuidString)",
                    deviceId: devId,
                    clientUpdatedAt: ISO8601DateFormatter().string(from: Date())
                )
            }
            if let rev = push.revision {
                syncRevision = rev
                CrossPlatformSyncAuthStore.setRevision(rev)
            }
            if !cloudUserId.isEmpty {
                lastSyncedUserId = cloudUserId
                CrossPlatformSyncAuthStore.setLastSyncedUserId(cloudUserId)
            }
            let dates = StudyRecordsEngine.loadCheckInDates()
            let weekActs = StudyRecordsEngine.currentWeekTotal(activity: StudyRecordsEngine.loadDailyStudyActivity())
            let savedCount = store.allItems().count
            let totalScore = savedCount * 10 + dates.count * 25 + weekActs * 5
            let display = UserDefaults.standard.string(forKey: "pangyi.cloud.displayName") ?? cloudUsername
            let rankRes = try? await syncApi.submitLeaderboard(
                token: token,
                score: totalScore,
                savedWords: savedCount,
                checkInDays: dates.count,
                streakDays: min(dates.count, 30),
                displayName: display.isEmpty ? cloudUsername : display,
                platform: "ios"
            )
            statusIsError = false
            if let r = rankRes {
                statusMessage = ru
                    ? "Синхронизация завершена: +\(addedItems) записей, ранг #\(r.rank) (\(r.score) очк.)."
                    : "双向智能同步完成！合并新增 \(addedItems) 条收藏，已回传云端（\(push.updatedAt.prefix(19))）· 全服第 \(r.rank) 名（\(r.score) 分）。"
            } else {
                statusMessage = ru
                    ? "Снимок объединён (+\(addedItems)) и сохранён в облаке."
                    : "双向智能同步完成！合并新增 \(addedItems) 条收藏，已回传云端（\(push.updatedAt.prefix(19))）。"
            }
        } catch {
            statusIsError = true
            statusMessage = ru
                ? "Ошибка умной синхронизации: проверьте сеть и Worker."
                : "智能双向同步失败，请检查网络连接与 Cloudflare Worker 部署状态。"
        }
    }

    @MainActor
    private func pullFromCloud() async {
        guard let token = ProEntitlementStore.cloudBearerToken(cloudToken), syncAuthorized else { return }
        isCloudBusy = true
        defer { isCloudBusy = false }
        do {
            let res = try await syncApi.pullSyncSnapshot(token: token)
            guard res.found, let raw = res.payloadJson, let data = raw.data(using: .utf8) else {
                statusIsError = false
                statusMessage = ru ? "В облаке пока нет сохранённого снимка." : "云端暂无备份快照，请先点击「上传到云端」。"
                return
            }
            if let outcome = CrossPlatformSyncV2Engine.applyRemoteJSON(raw, into: store) {
                if let rev = res.revision {
                    syncRevision = rev
                    CrossPlatformSyncAuthStore.setRevision(rev)
                }
                if !cloudUserId.isEmpty {
                    lastSyncedUserId = cloudUserId
                    CrossPlatformSyncAuthStore.setLastSyncedUserId(cloudUserId)
                }
                refresh()
                statusIsError = false
                statusMessage = ru
                    ? "Синхронизация (\(outcome.detectedFormat)): +\(outcome.addedItemsCount), удалено \(outcome.deletedItemsCount), дней +\(outcome.addedCheckInDaysCount)."
                    : "已从云端拉取合并（\(outcome.detectedFormat)）：新增 \(outcome.addedItemsCount) 条，同步删除 \(outcome.deletedItemsCount) 条，新增打卡 \(outcome.addedCheckInDaysCount) 天。"
                return
            }
            if let bundle = try? LocalBackupBundle.decodeValidated(from: data) {
                pendingImportPreview = LocalCommunityEngine.previewBackup(bundle, against: store)
            } else if let androidBridge = try? JSONDecoder().decode(AndroidBackupBridgePayload.self, from: data) {
                let converted = androidBridge.toLocalBackupBundle()
                pendingImportPreview = LocalCommunityEngine.previewBackup(converted, against: store)
            } else {
                statusIsError = true
                statusMessage = ru
                    ? "Не удалось распознать формат облачного снимка."
                    : "无法识别云端快照格式，请重新上传备份后再试。"
            }
        } catch {
            statusIsError = true
            statusMessage = ru
                ? "Ошибка загрузки облачного снимка. Проверьте сеть."
                : "云端快照拉取失败，请检查网络连接。"
        }
    }
}

struct LocalRankingDemoView: View {
    let ru: Bool
    let store: StudyRepository

    private static let cloudBaseURL: URL? = URL(string: "https://pangyi-ios-api.knm376870.workers.dev")

    @State private var entries: [LocalRankingMilestone] = []
    @State private var weekTotal: Int = 0
    @State private var cloudEntries: [CloudLeaderboardEntry] = []
    @State private var platformFilter: String = "all"
    @State private var myCloudRank: CloudLeaderboardEntry?
    @State private var authToken: String = AuthSessionStore.loadCloudToken() ?? ""
    @State private var authUsername: String = UserDefaults.standard.string(forKey: "pangyi.cloud.username") ?? ""
    @State private var authDisplayName: String = UserDefaults.standard.string(forKey: "pangyi.cloud.displayName") ?? ""
    @State private var inputUsername: String = ""
    @State private var inputPassword: String = ""
    @State private var inputDisplayName: String = ""
    @State private var isRegisterMode: Bool = false
    @State private var cloudStatus: String?
    @State private var cloudStatusIsError: Bool = false
    @State private var isBusy: Bool = false

    private var api: APIClient { APIClient(baseURL: Self.cloudBaseURL) }

    var body: some View {
        List {
            Section(ru ? "Аккаунт (iOS + Android)" : "旁译云端账号（iOS / Android 互通）") {
                if authToken.isEmpty {
                    Picker(ru ? "Режим" : "方式", selection: $isRegisterMode) {
                        Text(ru ? "Вход" : "登录").tag(false)
                        Text(ru ? "Регистрация" : "注册新账号").tag(true)
                    }
                    .pickerStyle(.segmented)

                    TextField(ru ? "Логин (3-32 латиница/цифры)" : "用户名（3-32位字母/数字/下划线）", text: $inputUsername)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField(ru ? "Пароль (от 6 симв.)" : "密码（至少 6 位）", text: $inputPassword)
                    if isRegisterMode {
                        TextField(ru ? "Имя в рейтинге" : "榜单显示昵称（可选）", text: $inputDisplayName)
                    }
                    Button {
                        Task { await performAuth() }
                    } label: {
                        Text(isBusy ? (ru ? "Загрузка..." : "处理中…") : (isRegisterMode ? (ru ? "Создать аккаунт" : "注册并登录") : (ru ? "Войти" : "登录")))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isBusy || inputUsername.trimmingCharacters(in: .whitespaces).count < 3 || inputPassword.count < 6)
                } else {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(authDisplayName.isEmpty ? authUsername : authDisplayName).font(.headline)
                            Text(ru ? "@\(authUsername) · вход выполнен на iOS" : "@\(authUsername) · iOS 端已登录").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(ru ? "Выйти" : "退出", role: .destructive) {
                            let oldToken = ProEntitlementStore.cloudBearerToken(authToken)
                            authToken = ""
                            authUsername = ""
                            authDisplayName = ""
                            myCloudRank = nil
                            AuthSessionStore.clear()
                            ProEntitlementStore.clear()
                            UserDefaults.standard.removeObject(forKey: "pangyi.cloud.username")
                            UserDefaults.standard.removeObject(forKey: "pangyi.cloud.displayName")
                            UserDefaults.standard.removeObject(forKey: "pangyi.cloud.userId")
                            CrossPlatformSyncAuthStore.resetAccountState()
                            NotificationCenter.default.post(name: .pangyiLeaderboardPrivacyDidChange, object: false)
                            if let oldToken {
                                let client = api
                                Task.detached {
                                    _ = try? await client.logoutCloudSession(token: oldToken)
                                }
                            }
                            cloudStatusIsError = false
                            cloudStatus = ru ? "Вы вышли из аккаунта." : "已退出登录。"
                        }
                        .buttonStyle(.bordered)
                    }

                    HStack(spacing: 10) {
                        Button {
                            Task { await submitMyScoreAndRefresh() }
                        } label: {
                            Label(ru ? "Отправить очки" : "上报我的积分", systemImage: "arrow.up.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isBusy)

                        Button {
                            Task { await refreshCloudLeaderboard() }
                        } label: {
                            Label(ru ? "Обновить" : "刷新榜单", systemImage: "arrow.clockwise")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .disabled(isBusy)
                    }
                }

                if let cloudStatus {
                    Text(cloudStatus)
                        .font(.caption)
                        .foregroundStyle(cloudStatusIsError ? Color.red : Color.secondary)
                }
            }

            if !cloudEntries.isEmpty {
                Section(ru ? "Общий рейтинг iOS + Android" : "双端全服实时排行榜（🍎 iOS + 🤖 Android）") {
                    if let mine = myCloudRank {
                        HStack {
                            Text("#\(mine.rank)").font(.headline.monospacedDigit()).foregroundStyle(.blue)
                            Text(ru ? "\(mine.displayName) (моё место)" : "\(mine.displayName)（我的排名）").font(.subheadline.bold())
                            Spacer()
                            Text(ru ? "\(mine.score) очк." : "\(mine.score) 分").font(.subheadline.bold().monospacedDigit()).foregroundStyle(.blue)
                        }
                    }
                    Picker(ru ? "Платформа" : "榜单筛选", selection: $platformFilter) {
                        Text(ru ? "Все" : "全服双端").tag("all")
                        Text("🍎 iOS").tag("ios")
                        Text("🤖 Android").tag("android")
                    }
                    .pickerStyle(.segmented)

                    ForEach(cloudEntries.filter { platformFilter == "all" || $0.platform.lowercased() == platformFilter }) { item in
                        HStack {
                            Text("#\(item.rank)")
                                .font(.headline.monospacedDigit())
                                .frame(width: 34, alignment: .leading)
                                .foregroundStyle(item.isCurrentUser ? .blue : .secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 4) {
                                    Text(item.displayName).font(.subheadline.weight(item.isCurrentUser ? .bold : .regular))
                                    Text(item.platform == "android" ? "🤖 Android" : "🍎 iOS")
                                        .font(.caption2)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(.secondary.opacity(0.15), in: Capsule())
                                }
                                Text(ru
                                     ? "Слов: \(item.savedWords) · Дней: \(item.checkInDays)"
                                     : "收藏 \(item.savedWords) 词 · 打卡 \(item.checkInDays) 天")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(ru ? "\(item.score) очк." : "\(item.score) 分")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(item.isCurrentUser ? .blue : .secondary)
                        }
                    }
                }
            }

            Section {
                HStack {
                    Text(ru ? "Учебных сессий на этой неделе (локально)" : "本周本机学习次数")
                        .font(.subheadline)
                    Spacer()
                    Text(ru ? "\(weekTotal)" : "\(weekTotal) 次")
                        .font(.subheadline.bold().monospacedDigit())
                        .foregroundStyle(Color("PangyiAccent"))
                }
            }
            Section(ru ? "Локальное сравнение с целями" : "本机目标档位对照（离线兜底）") {
                ForEach(entries) { entry in
                    HStack {
                        Text(entry.rankLabel)
                            .font(.headline.monospacedDigit())
                            .frame(width: 34, alignment: .leading)
                            .foregroundStyle(entry.isCurrentUser ? .blue : .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ru ? entry.titleRu : entry.titleZh)
                                .font(.subheadline.weight(entry.isCurrentUser ? .bold : .regular))
                            if entry.isCurrentUser {
                                Text(ru ? "Рассчитано из локального прогресса" : "按本机收藏与打卡实时折算")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(ru ? "\(entry.score) очк." : "\(entry.score) 分")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(entry.isCurrentUser ? .blue : .secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle(ru ? "Рейтинг и аккаунт" : "账号与双端排行榜")
        .accessibilityIdentifier("screen.ranking")
        .onAppear {
            authToken = AuthSessionStore.loadCloudToken() ?? ""
            authUsername = UserDefaults.standard.string(forKey: "pangyi.cloud.username") ?? ""
            authDisplayName = UserDefaults.standard.string(forKey: "pangyi.cloud.displayName") ?? ""
            entries = LocalCommunityEngine.buildLocalRanking(
                items: store.allItems(),
                checkInDates: StudyRecordsEngine.loadCheckInDates()
            )
            weekTotal = StudyRecordsEngine.currentWeekTotal(activity: StudyRecordsEngine.loadDailyStudyActivity())
            Task { await refreshCloudLeaderboard() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .pangyiLeaderboardPrivacyDidChange)) { _ in
            Task { await refreshCloudLeaderboard() }
        }
    }

    private func computeLocalScore() -> (score: Int, savedWords: Int, checkInDays: Int) {
        let saved = store.allItems().count
        let days = StudyRecordsEngine.loadCheckInDates().count
        return (saved * 10 + days * 25 + weekTotal * 5, saved, days)
    }

    @MainActor
    private func performAuth() async {
        isBusy = true
        defer { isBusy = false }
        let u = inputUsername.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let p = inputPassword
        let dn = inputDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let res: CloudAuthResponse
            if isRegisterMode {
                res = try await api.registerAccount(username: u, password: p, displayName: dn.isEmpty ? u : dn, platform: "ios")
            } else {
                res = try await api.loginAccount(username: u, password: p, platform: "ios")
            }
            let prevUid = UserDefaults.standard.string(forKey: "pangyi.cloud.userId") ?? ""
            if !prevUid.isEmpty && prevUid != res.user.id {
                CrossPlatformSyncAuthStore.resetAccountState()
                ProEntitlementStore.clear()
            }
            authToken = res.token
            authUsername = res.user.username
            authDisplayName = res.user.displayName
            AuthSessionStore.saveCloudToken(res.token)
            UserDefaults.standard.set(res.user.username, forKey: "pangyi.cloud.username")
            UserDefaults.standard.set(res.user.displayName, forKey: "pangyi.cloud.displayName")
            UserDefaults.standard.set(res.user.id, forKey: "pangyi.cloud.userId")
            inputPassword = ""
            cloudStatusIsError = false
            cloudStatus = ru ? "Вход выполнен." : "登录成功，正在同步双端排行榜…"
            await submitMyScoreAndRefresh()
        } catch let err as ServiceError {
            cloudStatusIsError = true
            cloudStatus = err.userMessage(ru: ru)
        } catch {
            cloudStatusIsError = true
            cloudStatus = ru ? "Не удалось подключиться к серверу." : "连接云端服务失败，请确认 Worker 已部署。"
        }
    }

    @MainActor
    private func submitMyScoreAndRefresh() async {
        guard let token = ProEntitlementStore.cloudBearerToken(authToken) else { return }
        isBusy = true
        defer { isBusy = false }
        let stats = computeLocalScore()
        do {
            let sub = try await api.submitLeaderboard(
                token: token,
                score: stats.score,
                savedWords: stats.savedWords,
                checkInDays: stats.checkInDays,
                streakDays: min(stats.checkInDays, 30),
                displayName: authDisplayName.isEmpty ? authUsername : authDisplayName,
                platform: "ios"
            )
            cloudStatusIsError = false
            if let rank = sub.rank {
                cloudStatus = ru ? "Очки обновлены: место #\(rank)" : "积分已上报：当前全服第 #\(rank) 名（\(sub.score) 分）"
            } else {
                cloudStatus = ru ? "Очки сохранены (\(sub.score)); участие в рейтинге скрыто." : "个人积分已保存（\(sub.score) 分）；当前已隐藏排行，不公开展示。"
            }
            await refreshCloudLeaderboard()
        } catch let err as ServiceError {
            cloudStatusIsError = true
            cloudStatus = err.userMessage(ru: ru)
        } catch {
            cloudStatusIsError = true
            cloudStatus = ru ? "Не удалось отправить очки." : "积分上报失败，请检查网络或 Worker 部署状态。"
        }
    }

    @MainActor
    private func refreshCloudLeaderboard() async {
        do {
            let res = try await api.fetchLeaderboardTop(token: ProEntitlementStore.cloudBearerToken(authToken), limit: 50)
            cloudEntries = res.entries
            myCloudRank = res.myRank
        } catch {
            // Keep offline local ranking silently when backend is not deployed yet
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

private struct AndroidSavedVocabBridge: Decodable {
    let id: String
    let lemma: String
    let stress: String
    let gloss: String
}

private struct AndroidBackupBridgePayload: Decodable {
    let savedVocab: [AndroidSavedVocabBridge]?
    let studyHeatmap: [String: Int]?

    func toLocalBackupBundle() -> LocalBackupBundle {
        let nowISO = ISO8601DateFormatter().string(from: Date())
        let studyItems: [StudyItem] = (savedVocab ?? []).map { v in
            StudyItem(
                id: v.id.isEmpty ? nil : v.id,
                kind: .word,
                russianText: v.lemma,
                stressedText: v.stress.isEmpty ? v.lemma : v.stress,
                lemma: v.lemma,
                chineseMeaning: v.gloss
            )
        }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"

        let dates: [String] = (studyHeatmap ?? [:]).compactMap { key, count in
            guard count > 0, let epochDay = Int64(key) else { return nil }
            let date = Date(timeIntervalSince1970: Double(epochDay) * 86_400.0)
            return formatter.string(from: date)
        }.sorted()

        return LocalBackupBundle(
            schemaVersion: LocalBackupBundle.currentSchemaVersion,
            version: 1,
            deviceOnly: false,
            generatedAtISO: nowISO,
            items: studyItems,
            checkInDates: dates,
            teams: []
        )
    }
}
