import SwiftUI
import UIKit
import PangyiCore

struct StudyArenaView: View {
    @EnvironmentObject private var account: AccountSessionObservable
    @EnvironmentObject private var proManager: ProMembershipManager
    let ru: Bool
    let api: APIClient
    let store: StudyRepository

    @State private var scope: LeaderboardScope = .today
    @State private var goalFilter: PangyiStudyGoal = .all
    @State private var board: LeaderboardResponse?
    @State private var isLoading = false
    @State private var showAuthSheet = false
    @State private var showProfileEditor = false
    @State private var showBattleCard = false
    @State private var showingProPaywall = false
    @State private var selectedCheerType: StudyCheerType = .tea
    @State private var toastMessage: String?
    @State private var localCheeredIds: Set<String> = []

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                stationHeroCard
                if !proManager.isPro {
                    Button {
                        showingProPaywall = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "crown.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.orange)
                            Text(ru ? "Откройте Pro — значок «Pro Экспресс» в рейтинге и 100 переводов/день" : "开通旁译 Pro · 点亮西伯利亚榜单「Pro 特快」专属铭牌")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                scopeAndGoalBar

                if let board {
                    if board.isOfflineFallback {
                        offlineCompanionBanner
                    }

                    if board.entries.count >= 3 {
                        podiumSection(top3: Array(board.entries.prefix(3)))
                    }

                    rankedListSection(entries: board.entries)
                } else if isLoading {
                    ProgressView(ru ? "Загружаем рейтинг…" : "正在连接西伯利亚自习风云榜…")
                        .padding(.vertical, 48)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color(.systemGroupedBackground))
        .accessibilityIdentifier("screen.ranking")
        .navigationTitle(ru ? "Транссиб · Рейтинг" : "西伯利亚自习风云榜")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showBattleCard = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel(ru ? "Поделиться карточкой" : "生成今日自习战报")

                Button {
                    if account.isLoggedIn {
                        showProfileEditor = true
                    } else {
                        showAuthSheet = true
                    }
                } label: {
                    Text(account.session?.user.avatar.emoji ?? "👩‍🚀")
                        .font(.title3)
                }
                .accessibilityLabel(ru ? "Профиль" : "账号与名片")
            }
        }
        .overlay(alignment: .bottom) {
            if let toastMessage {
                Text(toastMessage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.84), in: Capsule())
                    .padding(.bottom, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .refreshable {
            await reloadBoard()
        }
        .task {
            account.recordActivity(.general)
            await account.flushPendingHeartbeatIfLoggedIn()
            await reloadBoard()
        }
        .onChange(of: scope) { _, _ in
            Task { await reloadBoard() }
        }
        .onChange(of: goalFilter) { _, _ in
            Task { await reloadBoard() }
        }
        .onChange(of: account.session?.user) { _, _ in
            Task { await reloadBoard() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .pangyiLeaderboardPrivacyDidChange)) { _ in
            Task { await reloadBoard() }
        }
        .sheet(isPresented: $showAuthSheet) {
            AuthSheetView(ru: ru)
                .environmentObject(account)
        }
        .sheet(isPresented: $showProfileEditor) {
            ProfileEditorSheetView(ru: ru)
                .environmentObject(account)
        }
        .sheet(isPresented: $showingProPaywall) {
            PangyiProPaywallView(ru: ru)
                .environmentObject(proManager)
                .environmentObject(account)
        }
        .sheet(isPresented: $showBattleCard) {
            StudyBattleCardSheet(
                ru: ru,
                displayName: account.session?.user.displayName ?? (ru ? "Путешественник" : "旁译俄语学子"),
                avatar: account.session?.user.avatar ?? .cosmonaut,
                station: account.currentStation,
                todaySeconds: account.effectiveTodaySeconds,
                totalSeconds: account.effectiveTotalSeconds,
                rank: board?.myEntry?.rank ?? 1,
                totalLearners: max(1, board?.totalLearners ?? 1),
                mottoRu: account.session?.user.mottoRu ?? PangyiRussianMottos.all[0].ruStressed
            )
        }
    }

    // MARK: - Hero Railway Card

    private var stationHeroCard: some View {
        let station = account.currentStation
        let progress = station.progressToNext(totalSeconds: account.effectiveTotalSeconds)
        let minsToNext = station.minutesToNext(totalSeconds: account.effectiveTotalSeconds)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(station.emoji)
                            .font(.title2)
                        Text(station.name(ru: ru))
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                    }
                    if let next = station.nextStation {
                        Text(ru
                             ? "До станции «\(next.shortName(ru: true))» осталось \(minsToNext) мин"
                             : "距离下一站「\(next.emoji) \(next.shortName(ru: false))」还差 \(minsToNext) 分钟")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.82))
                    } else {
                        Text(ru ? "Вы достигли космодрома Байконур!" : "已抵达最高荣誉站点 · 拜科努尔宇航员！")
                            .font(.caption)
                            .foregroundStyle(.yellow)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(StudyArenaFallbackBuilder.formatDuration(account.effectiveTodaySeconds, ru: ru))
                        .font(.title3.weight(.heavy).monospacedDigit())
                        .foregroundStyle(.white)
                    HStack(spacing: 4) {
                        Circle()
                            .fill(account.isActivelyFocusing ? Color.green : Color.orange)
                            .frame(width: 7, height: 7)
                        Text(account.isActivelyFocusing
                             ? (ru ? "Активный фокус" : "有效学时计时中")
                             : (ru ? "Пауза (анти-AFK)" : "静置自动暂停"))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
            }

            // 7-station mini railway track
            VStack(spacing: 6) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.white.opacity(0.20))
                            .frame(height: 6)
                        Capsule()
                            .fill(LinearGradient(colors: [.yellow, .orange], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(12, geo.size.width * progress), height: 6)
                    }
                }
                .frame(height: 6)

                HStack {
                    ForEach(TransSiberianStation.allCases) { st in
                        let reached = (account.effectiveTotalSeconds / 60) >= st.minMinutes
                        Text(st.emoji)
                            .font(.caption2)
                            .opacity(reached ? 1.0 : 0.35)
                        if st != TransSiberianStation.allCases.last {
                            Spacer()
                        }
                    }
                }
            }

            // Live chase banner
            if let board {
                HStack(spacing: 8) {
                    if let targetName = board.nextTargetName, board.nextTargetGapSeconds > 0 {
                        Image(systemName: "flag.checkered")
                            .foregroundStyle(.yellow)
                        let gapMin = max(1, (board.nextTargetGapSeconds + 59) / 60)
                        Text(ru
                             ? "До обгона «\(targetName)» всего \(gapMin) мин!"
                             : "再学 \(gapMin) 分钟就能超越前一名「\(targetName)」！")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                    } else if let me = board.myEntry, me.rank == 1 {
                        Image(systemName: "crown.fill")
                            .foregroundStyle(.yellow)
                        Text(ru
                             ? "Вы возглавляете этот рейтинг! Так держать!"
                             : "你正领跑当前榜单第 1 名，继续稳住车头！")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    if let me = board.myEntry {
                        Text("#\(me.rank)")
                            .font(.subheadline.weight(.heavy).monospacedDigit())
                            .foregroundStyle(.yellow)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [Color(red: 0.11, green: 0.17, blue: 0.31), Color(red: 0.21, green: 0.27, blue: 0.45)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
    }

    // MARK: - Scope & Goal Filters

    private var scopeAndGoalBar: some View {
        VStack(spacing: 10) {
            Picker("", selection: $scope) {
                ForEach(LeaderboardScope.allCases) { item in
                    Text(item.title(ru: ru)).tag(item)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(PangyiStudyGoal.allCases) { g in
                            Button {
                                goalFilter = g
                            } label: {
                                Text(g.title(ru: ru))
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(
                                        goalFilter == g
                                        ? Color("PangyiAccent")
                                        : Color(.secondarySystemGroupedBackground),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(goalFilter == g ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Menu {
                    ForEach(StudyCheerType.allCases) { c in
                        Button {
                            selectedCheerType = c
                        } label: {
                            if selectedCheerType == c {
                                Label("\(c.emoji) \(c.label(ru: ru))", systemImage: "checkmark")
                            } else {
                                Text("\(c.emoji) \(c.label(ru: ru))")
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(selectedCheerType.emoji)
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                }
            }
        }
    }

    // MARK: - Offline Companion Banner

    private var offlineCompanionBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: account.isLoggedIn ? "wifi.slash" : "person.badge.plus")
                .foregroundStyle(Color("PangyiAccent"))
            VStack(alignment: .leading, spacing: 2) {
                Text(account.isLoggedIn
                     ? (ru ? "Оффлайн-зал (синхронизируется при подключении)" : "当前为离线伴学自习室（联网自动切全服实时榜）")
                     : (ru ? "Режим гостя · Войдите для участия в общем рейтинге" : "游客伴学预览中 · 登录后即可加入全服实时排行榜"))
                    .font(.caption.weight(.semibold))
                Text(ru ? "Ваши минуты сегодня уже учитываются и не пропадут." : "你今天的有效学时已本地记录，登录瞬间自动同步上云。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !account.isLoggedIn {
                Button(ru ? "Войти" : "去登录") {
                    showAuthSheet = true
                }
                .font(.caption.weight(.bold))
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - Top 3 Podium

    private func podiumSection(top3: [LeaderboardEntry]) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            podiumCard(entry: top3[1], medal: "🥈", tint: .gray, heightOffset: 0)
            podiumCard(entry: top3[0], medal: "🥇", tint: .orange, heightOffset: 16)
            podiumCard(entry: top3[2], medal: "🥉", tint: .brown, heightOffset: 0)
        }
        .padding(.top, 4)
    }

    private func podiumCard(entry: LeaderboardEntry, medal: String, tint: Color, heightOffset: CGFloat) -> some View {
        VStack(spacing: 6) {
            Text(medal).font(.title3)
            ZStack(alignment: .bottomTrailing) {
                Text(entry.avatar.emoji)
                    .font(.system(size: 32))
                    .frame(width: 52, height: 52)
                    .background(tint.opacity(0.14), in: Circle())
                    .overlay(Circle().stroke(entry.isMe ? Color("PangyiAccent") : tint.opacity(0.5), lineWidth: 2))
                if entry.isLiveNow {
                    Circle()
                        .fill(.green)
                        .frame(width: 11, height: 11)
                        .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 2))
                }
            }
            Text(entry.displayName)
                .font(.caption.weight(.bold))
                .lineLimit(1)
            Text(StudyArenaFallbackBuilder.formatDuration(entry.focusSeconds, ru: ru))
                .font(.caption.weight(.heavy).monospacedDigit())
                .foregroundStyle(Color("PangyiAccent"))
            Text("\(entry.activity.emoji) \(entry.activity.liveLabel(ru: ru))")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if !entry.isMe {
                Button {
                    Task { await cheer(entry) }
                } label: {
                    HStack(spacing: 3) {
                        Text(selectedCheerType.emoji)
                        Text("\(entry.cheersReceived)")
                            .monospacedDigit()
                    }
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        entry.cheeredByMeToday ? Color.green.opacity(0.18) : Color("PangyiAccent").opacity(0.12),
                        in: Capsule()
                    )
                    .foregroundStyle(entry.cheeredByMeToday ? .green : Color("PangyiAccent"))
                }
                .buttonStyle(.plain)
                .disabled(entry.cheeredByMeToday)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .padding(.top, heightOffset)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Ranked Learner List

    private func rankedListSection(entries: [LeaderboardEntry]) -> some View {
        VStack(spacing: 10) {
            ForEach(entries) { entry in
                HStack(spacing: 12) {
                    Text("\(entry.rank)")
                        .font(.subheadline.weight(.heavy).monospacedDigit())
                        .foregroundStyle(entry.rank <= 3 ? Color("PangyiAccent") : .secondary)
                        .frame(width: 24)

                    ZStack(alignment: .bottomTrailing) {
                        Text(entry.avatar.emoji)
                            .font(.title2)
                            .frame(width: 42, height: 42)
                            .background(Color(.tertiarySystemFill), in: Circle())
                        if entry.isLiveNow {
                            Circle()
                                .fill(.green)
                                .frame(width: 10, height: 10)
                                .overlay(Circle().stroke(Color(.secondarySystemGroupedBackground), lineWidth: 2))
                        }
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Text(entry.displayName)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            if entry.isPro || (entry.isMe && proManager.isPro) {
                                Text("PRO")
                                    .font(.system(size: 9, weight: .heavy))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(
                                        LinearGradient(
                                            colors: [Color.orange, Color.pink],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        ),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(.white)
                            }
                            if entry.isMe {
                                Text(ru ? "Вы" : "我")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Color("PangyiAccent"), in: Capsule())
                                    .foregroundStyle(.white)
                            }
                            ForEach(entry.parsedBadges.prefix(2)) { b in
                                Text("\(b.emoji) \(b.title(ru: ru))")
                                    .font(.system(size: 10, weight: .semibold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Color.orange.opacity(0.14), in: Capsule())
                                    .foregroundStyle(.orange)
                            }
                        }

                        HStack(spacing: 6) {
                            Text("\(entry.activity.emoji) \(entry.activity.liveLabel(ru: ru))")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(entry.isLiveNow ? .green : .secondary)
                            Text("·")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                            Text(entry.goal.title(ru: ru))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Text(entry.mottoRu)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .italic()
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    VStack(alignment: .trailing, spacing: 5) {
                        Text(StudyArenaFallbackBuilder.formatDuration(entry.focusSeconds, ru: ru))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(entry.isMe ? Color("PangyiAccent") : .primary)

                        if !entry.isMe {
                            Button {
                                Task { await cheer(entry) }
                            } label: {
                                HStack(spacing: 3) {
                                    Text(entry.cheeredByMeToday ? "✓" : selectedCheerType.emoji)
                                    Text("\(entry.cheersReceived)")
                                        .monospacedDigit()
                                }
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    entry.cheeredByMeToday ? Color.green.opacity(0.16) : Color("PangyiAccent").opacity(0.12),
                                    in: Capsule()
                                )
                                .foregroundStyle(entry.cheeredByMeToday ? .green : Color("PangyiAccent"))
                            }
                            .buttonStyle(.plain)
                            .disabled(entry.cheeredByMeToday)
                        }
                    }
                }
                .padding(12)
                .background(
                    entry.isMe
                    ? Color("PangyiAccent").opacity(0.10)
                    : Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(entry.isMe ? Color("PangyiAccent").opacity(0.45) : .clear, lineWidth: 1.5)
                )
            }
        }
    }

    // MARK: - Actions

    private func reloadBoard() async {
        isLoading = true
        defer { isLoading = false }

        do {
            let live = try await api.fetchStudyLeaderboard(
                scope: scope,
                goal: goalFilter,
                token: account.session?.token
            )
            board = live
        } catch {
            // Seamless offline companion board fallback
            board = StudyArenaFallbackBuilder.build(
                scope: scope,
                goal: goalFilter,
                meUser: account.session?.user,
                myTodaySeconds: account.effectiveTodaySeconds,
                myWeekSeconds: account.effectiveWeekSeconds,
                myTotalSeconds: account.effectiveTotalSeconds,
                myActivity: account.activeActivity,
                cheeredIds: localCheeredIds,
                ru: ru
            )
        }
    }

    private func cheer(_ entry: LeaderboardEntry) async {
        if AppPreferencesStore.load().hapticsEnabled {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }

        if let board, !board.isOfflineFallback {
            guard let token = account.session?.token else {
                showAuthSheet = true
                return
            }
            do {
                _ = try await api.sendLeaderboardCheer(
                    token: token,
                    toUserId: entry.userId,
                    cheerType: selectedCheerType
                )
                showToast(selectedCheerType.toast(target: entry.displayName, ru: ru))
                await reloadBoard()
            } catch let err as AuthAPIError {
                showToast(err.message(ru: ru))
            } catch {
                showToast(ru ? "Не удалось отправить поддержку." : "暂时无法送出鼓励，请稍后重试。")
            }
        } else {
            localCheeredIds.insert(entry.userId)
            account.focusTracker.markCheeredLocally(userId: entry.userId)
            showToast(selectedCheerType.toast(target: entry.displayName, ru: ru))
            await reloadBoard()
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            toastMessage = text
        }
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            withAnimation {
                if toastMessage == text { toastMessage = nil }
            }
        }
    }
}

// MARK: - Shareable Study Battle Card Sheet

struct StudyBattleCardSheet: View {
    @Environment(\.dismiss) private var dismiss
    let ru: Bool
    let displayName: String
    let avatar: PangyiAvatar
    let station: TransSiberianStation
    let todaySeconds: Int
    let totalSeconds: Int
    let rank: Int
    let totalLearners: Int
    let mottoRu: String

    @State private var renderedImage: Image?

    private var beatPercent: Int {
        guard totalLearners > 1 else { return 99 }
        return max(1, min(99, Int(Double(totalLearners - rank) / Double(totalLearners) * 100.0)))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                cardPreview
                    .padding(.horizontal, 20)

                if let renderedImage {
                    ShareLink(
                        item: renderedImage,
                        preview: SharePreview(
                            ru ? "Отчёт Панъи · Транссиб" : "旁译俄语 · 今日西伯利亚自习战报",
                            image: renderedImage
                        )
                    ) {
                        Label(ru ? "Поделиться карточкой" : "一键保存 / 分享今日俄语战报", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.horizontal, 20)
                }

                Spacer()
            }
            .padding(.top, 16)
            .navigationTitle(ru ? "Карточка прогресса" : "今日俄语自习战报")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ru ? "Закрыть" : "关闭") { dismiss() }
                }
            }
            .onAppear {
                let renderer = ImageRenderer(content: cardPreview.frame(width: 340))
                renderer.scale = 3.0
                if let uiImg = renderer.uiImage {
                    renderedImage = Image(uiImage: uiImg)
                }
            }
        }
    }

    private var cardPreview: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("旁译俄语 · PANGYI")
                        .font(.caption.weight(.heavy))
                        .tracking(1.2)
                        .foregroundStyle(.yellow)
                    Text(ru ? "Транссибирский билет учёбы" : "西伯利亚俄语自习专列 · 今日战报")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
                Spacer()
                Text(avatar.emoji)
                    .font(.system(size: 36))
                    .frame(width: 52, height: 52)
                    .background(.white.opacity(0.14), in: Circle())
            }

            HStack(spacing: 12) {
                statBox(
                    title: ru ? "Сегодня" : "今日有效学时",
                    value: StudyArenaFallbackBuilder.formatDuration(todaySeconds, ru: ru)
                )
                statBox(
                    title: ru ? "Обогнали" : "超越同路人",
                    value: "\(beatPercent)%"
                )
                statBox(
                    title: ru ? "Ранг" : "当前排名",
                    value: "#\(rank)"
                )
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("\(station.emoji) \(station.name(ru: ru))")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                Text("«\(mottoRu)»")
                    .font(.subheadline)
                    .italic()
                    .foregroundStyle(.white.opacity(0.85))
            }

            HStack {
                Text(displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.75))
                Spacer()
                Text(ru ? "Всего: \(StudyArenaFallbackBuilder.formatDuration(totalSeconds, ru: true))" : "累计有效学时 \(StudyArenaFallbackBuilder.formatDuration(totalSeconds, ru: false))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.yellow.opacity(0.9))
            }
        }
        .padding(20)
        .background(
            LinearGradient(
                colors: [Color(red: 0.09, green: 0.14, blue: 0.26), Color(red: 0.22, green: 0.19, blue: 0.36)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(.yellow.opacity(0.35), lineWidth: 1.5)
        )
    }

    private func statBox(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.7))
            Text(value)
                .font(.headline.weight(.heavy).monospacedDigit())
                .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
