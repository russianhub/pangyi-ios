import XCTest
@testable import PangyiCore

final class AuthAndArenaEngineTests: XCTestCase {
    func testTransSiberianStationsProgression() {
        XCTAssertEqual(TransSiberianStation.station(forTotalSeconds: 0), .vladivostok)
        XCTAssertEqual(TransSiberianStation.station(forTotalSeconds: 60 * 60), .baikal)
        XCTAssertEqual(TransSiberianStation.station(forTotalSeconds: 180 * 60), .ural)
        XCTAssertEqual(TransSiberianStation.station(forTotalSeconds: 420 * 60), .kazan)
        XCTAssertEqual(TransSiberianStation.station(forTotalSeconds: 900 * 60), .spb)
        XCTAssertEqual(TransSiberianStation.station(forTotalSeconds: 1800 * 60), .moscow)
        XCTAssertEqual(TransSiberianStation.station(forTotalSeconds: 3600 * 60), .baikonur)

        let st = TransSiberianStation.baikal
        XCTAssertEqual(st.nextStation, .ural)
        XCTAssertEqual(st.minutesToNext(totalSeconds: 90 * 60), 90)
        XCTAssertEqual(st.progressToNext(totalSeconds: 120 * 60), 0.5, accuracy: 0.001)
    }

    func testStudyFocusTrackerAntiAFK() {
        let suite = "pangyi.test.focus.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let tracker = StudyFocusTracker(defaults: defaults)
        let t0 = Date(timeIntervalSince1970: 1_750_000_000)

        // No interaction yet -> tick is paused
        XCTAssertFalse(tracker.tick(now: t0))

        // User interacts in review mode
        tracker.recordInteraction(activity: .review, at: t0)
        XCTAssertTrue(tracker.tick(now: t0.addingTimeInterval(20)))
        XCTAssertEqual(tracker.todaySeconds(on: t0), 20)
        XCTAssertEqual(tracker.activeActivity, .review)

        // User goes AFK for 120 seconds (> 90s threshold) -> auto-paused, zero added!
        XCTAssertFalse(tracker.tick(now: t0.addingTimeInterval(120)))
        XCTAssertEqual(tracker.todaySeconds(on: t0), 20)

        // Consume & restore pending sync seconds
        let pending = tracker.consumePendingSyncSeconds()
        XCTAssertEqual(pending, 20)
        XCTAssertEqual(tracker.consumePendingSyncSeconds(), 0)
        tracker.restorePendingSyncSeconds(pending)
        XCTAssertEqual(tracker.consumePendingSyncSeconds(), 20)
    }

    func testAuthSessionStorePersistence() {
        let suite = "pangyi.test.auth.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertNil(AuthSessionStore.load(defaults: defaults))
        let payload = AuthSessionPayload(
            token: "jwt.test.token",
            user: AuthUserProfile(
                id: "u_1",
                username: "ivan",
                email: "ivan@example.com",
                displayName: "伊万",
                avatarId: "bear",
                studyGoal: "trki"
            ),
            stats: AuthStudyStats(
                todaySeconds: 1200,
                weekSeconds: 4800,
                totalSeconds: 7200,
                activeDays: 4,
                station: AuthStationPayload.from(totalSeconds: 7200)
            )
        )
        AuthSessionStore.save(payload, defaults: defaults)
        XCTAssertEqual(AuthSessionStore.load(defaults: defaults), payload)
        AuthSessionStore.clear(defaults: defaults)
        XCTAssertNil(AuthSessionStore.load(defaults: defaults))
    }

    func testFallbackLeaderboardRanksAndComputesChaseGap() {
        let board = StudyArenaFallbackBuilder.build(
            scope: .today,
            goal: .all,
            meUser: nil,
            myTodaySeconds: 40 * 60, // 40 min -> right behind 41 min peer_kazan
            myWeekSeconds: 120 * 60,
            myTotalSeconds: 120 * 60,
            myActivity: .flashcard,
            cheeredIds: ["peer_kazan"],
            ru: false
        )

        XCTAssertTrue(board.isOfflineFallback)
        XCTAssertNotNil(board.myEntry)
        XCTAssertEqual(board.nextTargetName, "喀山拉手风琴的陈")
        XCTAssertEqual(board.nextTargetGapSeconds, 120) // 41*60 - 40*60 + 60 = 120s
        let kazan = board.entries.first { $0.userId == "peer_kazan" }
        XCTAssertEqual(kazan?.cheeredByMeToday, true)
    }

    func testLocalOfflineAccountRegistryLifecycle() throws {
        let suite = "pangyi.test.localreg.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let created = try LocalOfflineAccountRegistry.register(
            username: "katya_spb",
            email: "katya@example.com",
            password: "Password123",
            displayName: "卡佳同学",
            avatarId: "cat",
            studyGoal: "tem4",
            mottoRu: "Век живи́ — век учи́сь",
            guestFocusSeconds: 600,
            defaults: defaults
        )
        XCTAssertTrue(created.isLocalOfflineAccount)
        XCTAssertEqual(created.user.displayName, "卡佳同学")
        XCTAssertEqual(created.stats.todaySeconds, 600)

        // Duplicate username must throw .usernameTaken
        XCTAssertThrowsError(try LocalOfflineAccountRegistry.register(
            username: "KATYA_SPB",
            email: nil,
            password: "Password123",
            displayName: nil,
            avatarId: "bear",
            studyGoal: "cet4",
            mottoRu: "",
            guestFocusSeconds: 0,
            defaults: defaults
        )) { error in
            XCTAssertEqual(error as? AuthAPIError, .usernameTaken)
        }

        // Login with email & wrong password check
        let tracker = StudyFocusTracker(defaults: defaults)
        XCTAssertThrowsError(try LocalOfflineAccountRegistry.login(
            identifier: "katya@example.com",
            password: "wrong",
            tracker: tracker,
            defaults: defaults
        ))
        let loggedIn = try LocalOfflineAccountRegistry.login(
            identifier: "KATYA@example.com",
            password: "Password123",
            tracker: tracker,
            defaults: defaults
        )
        XCTAssertEqual(loggedIn.user.id, created.user.id)

        // Profile update
        let updated = LocalOfflineAccountRegistry.updateProfile(
            userId: created.user.id,
            displayName: "圣彼得堡卡佳",
            avatarId: "swan",
            studyGoal: "trki",
            mottoRu: "Зна́ние — си́ла",
            isAnonymousOnBoard: true,
            defaults: defaults
        )
        XCTAssertEqual(updated?.displayName, "圣彼得堡卡佳")
        XCTAssertEqual(updated?.avatarId, "swan")
        XCTAssertEqual(updated?.isAnonymousOnBoard, true)
        XCTAssertEqual(updated?.leaderboardPublic, false)

        // Ensure stored password hash uses stretched v2 format (not legacy plain SHA-256)
        if let rawData = defaults.data(forKey: "pangyi.auth.localAccounts.v1"),
           let rawString = String(data: rawData, encoding: .utf8) {
            XCTAssertTrue(rawString.contains("\"v2:"))
            XCTAssertFalse(rawString.contains("Password123"))
        } else {
            XCTFail("Expected local accounts data to exist")
        }
    }

    func testLocalAccountPermanentDeletion() throws {
        let suiteName = "pangyi.test.delete.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let session = try LocalOfflineAccountRegistry.register(
            username: "delete_me_user",
            email: "delete@pangyi.app",
            password: "password123",
            displayName: "测试注销",
            avatarId: "matryoshka",
            studyGoal: "trki_a2",
            mottoRu: "Вперёд!",
            guestFocusSeconds: 120,
            defaults: defaults
        )
        LocalOfflineAccountRegistry.deleteAccount(userId: session.user.id, defaults: defaults)
        let tracker = StudyFocusTracker(defaults: defaults)
        XCTAssertThrowsError(
            try LocalOfflineAccountRegistry.login(
                identifier: "delete_me_user",
                password: "password123",
                tracker: tracker,
                defaults: defaults
            )
        ) { error in
            XCTAssertEqual(error as? AuthAPIError, .invalidCredentials)
        }
    }

    func testLeaderboardPrivacyDefaultsFailClosed() throws {
        // Default initialized profile must hide from public leaderboards
        let defaultUser = AuthUserProfile(
            id: "u_priv",
            username: "priv_user",
            displayName: "隐私测试",
            avatarId: "cat",
            studyGoal: "cet4"
        )
        XCTAssertFalse(defaultUser.isLeaderboardPublic)
        XCTAssertTrue(defaultUser.isAnonymousOnBoard)

        // Legacy payload without leaderboardPublic field must decode fail-closed (false)
        let legacyJSON = #"{"id":"u_old","username":"old","displayName":"老用户","avatarId":"bear","studyGoal":"trki","mottoRu":"hi","isAnonymousOnBoard":false,"currentActivity":"general","cheersReceived":0}"#
        let decoded = try JSONDecoder().decode(AuthUserProfile.self, from: Data(legacyJSON.utf8))
        XCTAssertFalse(decoded.isLeaderboardPublic)

        // Hidden score submit response with null rank must decode cleanly
        let hiddenSubmitJSON = #"{"ok":true,"leaderboardPublic":false,"rank":null,"score":120,"savedWords":5,"checkInDays":2,"streakDays":2,"updatedAt":"2026-12-20T00:00:00Z"}"#
        let submit = try JSONDecoder().decode(CloudLeaderboardSubmitResponse.self, from: Data(hiddenSubmitJSON.utf8))
        XCTAssertTrue(submit.ok)
        XCTAssertNil(submit.rank)
        XCTAssertEqual(submit.leaderboardPublic, false)
    }

    func testAuthSessionStoreKeychainRedactionAndLegacyMigration() throws {
        let suite = "pangyi.test.auth.keychain.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        final class InMemorySecrets: @unchecked Sendable {
            private let lock = NSLock()
            var map: [String: String] = [:]
            func save(_ value: String, account: String) -> Bool {
                lock.lock(); defer { lock.unlock() }
                map[account] = value
                return true
            }
            func load(account: String) -> String? {
                lock.lock(); defer { lock.unlock() }
                return map[account]
            }
            func delete(account: String) {
                lock.lock(); defer { lock.unlock() }
                map.removeValue(forKey: account)
            }
        }

        let mem = InMemorySecrets()
        let secretStore = PangyiSecretBacking(
            save: { mem.save($0, account: $1) },
            load: { mem.load(account: $0) },
            delete: { mem.delete(account: $0) }
        )

        let payload = AuthSessionPayload(
            token: "bearer_live_secret_token_xyz",
            user: AuthUserProfile(
                id: "u_kc_1",
                username: "katya",
                email: "katya@example.com",
                displayName: "卡佳",
                avatarId: "cat",
                studyGoal: "trki"
            ),
            stats: AuthStudyStats(
                todaySeconds: 300,
                weekSeconds: 900,
                totalSeconds: 1800,
                activeDays: 2,
                station: AuthStationPayload.from(totalSeconds: 1800)
            )
        )

        // 1. Save with Keychain backing: UserDefaults JSON must NOT contain the raw Bearer token
        AuthSessionStore.save(payload, defaults: defaults, secretStore: secretStore)
        let rawDefaultsData = try XCTUnwrap(defaults.data(forKey: "pangyi.auth.session.v1"))
        let rawDefaultsText = String(data: rawDefaultsData, encoding: .utf8) ?? ""
        XCTAssertFalse(rawDefaultsText.contains("bearer_live_secret_token_xyz"))
        XCTAssertNil(defaults.string(forKey: "pangyi.cloud.token"))
        XCTAssertEqual(mem.load(account: AuthSessionStore.sessionTokenKeychainAccount), "bearer_live_secret_token_xyz")
        XCTAssertEqual(mem.load(account: AuthSessionStore.cloudTokenKeychainAccount), "bearer_live_secret_token_xyz")

        // 2. Load hydrates full payload from Keychain
        XCTAssertEqual(AuthSessionStore.load(defaults: defaults, secretStore: secretStore), payload)
        XCTAssertEqual(AuthSessionStore.loadCloudToken(defaults: defaults, secretStore: secretStore), "bearer_live_secret_token_xyz")

        // 3. Fail-closed if Keychain item is missing on redacted record
        mem.delete(account: AuthSessionStore.sessionTokenKeychainAccount)
        XCTAssertNil(AuthSessionStore.load(defaults: defaults, secretStore: secretStore))

        // 4. Legacy plaintext UserDefaults session & cloud token auto-migrate and get scrubbed
        let legacyData = try JSONEncoder().encode(payload)
        defaults.set(legacyData, forKey: "pangyi.auth.session.v1")
        defaults.set("legacy_cloud_token_abc", forKey: "pangyi.cloud.token")
        mem.delete(account: AuthSessionStore.cloudTokenKeychainAccount)

        let migrated = AuthSessionStore.load(defaults: defaults, secretStore: secretStore)
        XCTAssertEqual(migrated, payload)
        let postMigrateText = String(data: try XCTUnwrap(defaults.data(forKey: "pangyi.auth.session.v1")), encoding: .utf8) ?? ""
        XCTAssertFalse(postMigrateText.contains("bearer_live_secret_token_xyz"))
        XCTAssertNil(defaults.string(forKey: "pangyi.cloud.token"))

        // 5. Clear wipes both UserDefaults and Keychain accounts
        AuthSessionStore.clear(defaults: defaults, secretStore: secretStore)
        XCTAssertNil(AuthSessionStore.load(defaults: defaults, secretStore: secretStore))
        XCTAssertNil(AuthSessionStore.loadCloudToken(defaults: defaults, secretStore: secretStore))
        XCTAssertNil(mem.load(account: AuthSessionStore.sessionTokenKeychainAccount))
        XCTAssertNil(mem.load(account: AuthSessionStore.cloudTokenKeychainAccount))
    }

    func testLocalRankingMilestonesProvideRussianTitles() {
        let milestones = LocalCommunityEngine.buildLocalRanking(items: [], checkInDates: [])
        XCTAssertEqual(milestones.count, 4)
        for m in milestones {
            XCTAssertFalse(m.titleZh.isEmpty)
            XCTAssertFalse(m.titleRu.isEmpty)
            XCTAssertNotEqual(m.titleRu, m.titleZh)
        }
    }
}
