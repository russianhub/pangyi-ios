import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct CloudUser: Codable, Equatable, Sendable {
    public let id: String
    public let username: String
    public let displayName: String
    public let platform: String
    public let createdAt: String
}

public struct CloudAuthResponse: Codable, Equatable, Sendable {
    public let token: String
    public let user: CloudUser
}

public struct CloudLeaderboardEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: String { userId }
    public let rank: Int
    public let userId: String
    public let displayName: String
    public let platform: String
    public let score: Int
    public let savedWords: Int
    public let checkInDays: Int
    public let streakDays: Int
    public let updatedAt: String
    public let isCurrentUser: Bool
}

public struct CloudLeaderboardResponse: Codable, Equatable, Sendable {
    public let entries: [CloudLeaderboardEntry]
    public let myRank: CloudLeaderboardEntry?
}

public struct CloudLeaderboardSubmitResponse: Codable, Equatable, Sendable {
    public let ok: Bool
    public let rank: Int
    public let score: Int
    public let savedWords: Int
    public let checkInDays: Int
    public let streakDays: Int
    public let updatedAt: String
}

public struct CloudSyncPushResponse: Codable, Equatable, Sendable {
    public let ok: Bool
    public let updatedAt: String
    public let schemaVersion: Int
}

public struct CloudSyncPullResponse: Codable, Equatable, Sendable {
    public let found: Bool
    public let payloadJson: String?
    public let schemaVersion: Int?
    public let platform: String?
    public let updatedAt: String?
}

private struct CloudRegisterPayload: Encodable {
    let username: String
    let password: String
    let displayName: String
    let platform: String
}

private struct CloudLoginPayload: Encodable {
    let username: String
    let password: String
    let platform: String
}

private struct CloudLeaderboardSubmitPayload: Encodable {
    let score: Int
    let savedWords: Int
    let checkInDays: Int
    let streakDays: Int
    let platform: String
    let displayName: String
}

private struct CloudLeaderboardTopPayload: Encodable {
    let limit: Int
}

private struct CloudSyncPushPayload: Encodable {
    let payloadJson: String
    let schemaVersion: Int
    let platform: String
}

extension APIClient {
    private func postAuthorized<Input: Encodable, Output: Decodable>(
        _ path: String,
        payload: Input,
        bearerToken: String? = nil
    ) async throws -> Output {
        var request = try makeRequest(path)
        request.timeoutInterval = 15
        if let token = bearerToken, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(payload)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            if Task.isCancelled || error.code == .cancelled { throw CancellationError() }
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost: throw ServiceError.offline
            case .timedOut: throw ServiceError.timeout
            default: throw ServiceError.unavailable
            }
        }
        guard let http = response as? HTTPURLResponse else { throw ServiceError.invalidResponse }
        switch http.statusCode {
        case 200...299:
            guard let decoded = try? JSONDecoder().decode(Output.self, from: data) else {
                throw ServiceError.invalidResponse
            }
            return decoded
        case 400, 409, 413, 422: throw ServiceError.invalidInput
        case 401, 403: throw ServiceError.authorization
        case 408, 504, 524: throw ServiceError.timeout
        case 429: throw ServiceError.quota
        case 500...599: throw ServiceError.unavailable
        default: throw ServiceError.invalidResponse
        }
    }

    public func registerAccount(
        username: String,
        password: String,
        displayName: String,
        platform: String = "ios"
    ) async throws -> CloudAuthResponse {
        try await postAuthorized(
            "auth/register",
            payload: CloudRegisterPayload(
                username: username,
                password: password,
                displayName: displayName,
                platform: platform
            )
        )
    }

    public func loginAccount(
        username: String,
        password: String,
        platform: String = "ios"
    ) async throws -> CloudAuthResponse {
        try await postAuthorized(
            "auth/login",
            payload: CloudLoginPayload(username: username, password: password, platform: platform)
        )
    }

    public func submitLeaderboard(
        token: String,
        score: Int,
        savedWords: Int,
        checkInDays: Int,
        streakDays: Int,
        displayName: String,
        platform: String = "ios"
    ) async throws -> CloudLeaderboardSubmitResponse {
        try await postAuthorized(
            "leaderboard/submit",
            payload: CloudLeaderboardSubmitPayload(
                score: score,
                savedWords: savedWords,
                checkInDays: checkInDays,
                streakDays: streakDays,
                platform: platform,
                displayName: displayName
            ),
            bearerToken: token
        )
    }

    public func fetchLeaderboardTop(
        token: String?,
        limit: Int = 50
    ) async throws -> CloudLeaderboardResponse {
        try await postAuthorized(
            "leaderboard/top",
            payload: CloudLeaderboardTopPayload(limit: limit),
            bearerToken: token
        )
    }

    public func pushSyncSnapshot(
        token: String,
        payloadJson: String,
        schemaVersion: Int = 1,
        platform: String = "ios"
    ) async throws -> CloudSyncPushResponse {
        try await postAuthorized(
            "sync/push",
            payload: CloudSyncPushPayload(
                payloadJson: payloadJson,
                schemaVersion: schemaVersion,
                platform: platform
            ),
            bearerToken: token
        )
    }

    public func pullSyncSnapshot(token: String) async throws -> CloudSyncPullResponse {
        try await postAuthorized(
            "sync/pull",
            payload: [String: String](),
            bearerToken: token
        )
    }
}
