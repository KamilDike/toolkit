import Foundation

struct AIUsageAccount: Codable, Equatable, Identifiable {
    let id: UUID
    var name: String

    init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
    }
}

struct CodexAccount: Decodable, Equatable {
    let type: String
    let email: String?
    let planType: String?
    let workspaceName: String?
}

struct CodexRateLimits: Decodable {
    let rateLimits: Snapshot?
    let rateLimitsByLimitId: [String: Snapshot]?

    private var defaultID: String { rateLimits?.limitId ?? "codex" }

    var plan: String? {
        rateLimitsByLimitId?[defaultID]?.planType ?? rateLimits?.planType
    }

    var buckets: [AIUsageBucket] {
        let limits = rateLimitsByLimitId ?? [:]
        let ids = [defaultID] + limits.keys.filter { $0 != defaultID }.sorted()
        return ids.compactMap { id in
            let snapshot = limits[id]
            let fallback = id == defaultID ? rateLimits : nil
            let windows = [snapshot?.primary ?? fallback?.primary, snapshot?.secondary ?? fallback?.secondary]
                .compactMap { $0 }
            guard !windows.isEmpty else { return nil }
            return AIUsageBucket(id: id, name: snapshot?.limitName ?? fallback?.limitName, windows: windows)
        }
    }

    struct Snapshot: Decodable {
        let limitId: String?
        let limitName: String?
        let planType: String?
        let primary: AIUsageWindow?
        let secondary: AIUsageWindow?
    }
}

struct AIUsageBucket: Equatable, Identifiable {
    let id: String
    let name: String?
    let windows: [AIUsageWindow]
}

struct AIUsageWindow: Decodable, Equatable {
    private let usedPercent: Int
    let windowDurationMins: Int?
    let resetsAt: Int64?

    var percentUsed: Int { min(100, max(0, usedPercent)) }
    var remainingPercent: Int { 100 - percentUsed }
    var minutes: Int? { windowDurationMins }
    var reset: Date? { resetsAt.map { Date(timeIntervalSince1970: Double($0)) } }
}

struct AIUsageReading {
    let account: CodexAccount
    let limits: Result<CodexRateLimits, AIUsageFailure>
}

enum AIUsageFailure: Error, Equatable, LocalizedError {
    case cliMissing, cliUnavailable, storage, unsupported, unavailable, noUsage, signedOut, loginFailed, timeout

    var errorDescription: String? {
        switch self {
        case .cliMissing: return "Install the ChatGPT app or Codex CLI, then refresh."
        case .cliUnavailable: return "Couldn’t start Codex. Check the installation and try again."
        case .storage: return "Couldn’t access this account’s storage. Check MacTools permissions in Application Support, then try again."
        case .unsupported: return "This Codex version doesn’t support this request. Update Codex and try again."
        case .noUsage: return "Codex returned no usage data for this account."
        case .unavailable: return "Codex usage is temporarily unavailable. Try refreshing."
        case .signedOut: return "Sign in to ChatGPT in AI Usage Settings."
        case .loginFailed: return "Sign-in failed. Check that device code authorization is enabled in ChatGPT Security settings, then try again."
        case .timeout: return "Codex took too long to respond. Try again."
        }
    }
}
