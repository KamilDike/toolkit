import Foundation
import os

struct CodexDeviceCode: Decodable {
    let type: String
    let loginId: String
    let verificationUrl: URL
    let userCode: String
}

struct CodexUsageClient {
    var executable: URL?
    var requestTimeout: Duration = .seconds(15)

    func read(home: URL) async throws -> AIUsageReading {
        try await withServer(home: home) { server in
            let response: AccountReply = try server.request(
                "account/read", params: ["refreshToken": false], timeout: requestTimeout
            )
            guard let account = response.account, account.type == "chatgpt" else {
                throw AIUsageFailure.signedOut
            }
            do {
                let limits: CodexRateLimits = try server.request(
                    "account/rateLimits/read", params: ["excludeResetCreditDetails": true], timeout: requestTimeout
                )
                return AIUsageReading(account: account, limits: .success(limits))
            } catch {
                return AIUsageReading(account: account, limits: .failure(Self.failure(for: error)))
            }
        }
    }

    func signIn(home: URL, showCode: @escaping @Sendable (CodexDeviceCode) -> Void) async throws {
        try await withServer(home: home) { server in
            let code: CodexDeviceCode
            do {
                code = try server.request(
                    "account/login/start", params: ["type": "chatgptDeviceCode"], timeout: requestTimeout
                )
            } catch let error as CodexAppServer.RPCError {
                throw error.failure == .unsupported ? error.failure : AIUsageFailure.loginFailed
            }
            guard code.type == "chatgptDeviceCode",
                  code.verificationUrl.scheme == "https",
                  code.verificationUrl.host == "auth.openai.com",
                  code.verificationUrl.user == nil,
                  code.verificationUrl.password == nil
            else { throw AIUsageFailure.unsupported }
            showCode(code)
            try server.waitForLogin(code.loginId)
        }
    }

    private func withServer<T>(
        home: URL,
        operation: @escaping (CodexAppServer) throws -> T
    ) async throws -> T {
        let directories = Self.searchDirectories
        guard let executable = executable ?? Self.findExecutable(directories) else {
            throw AIUsageFailure.cliMissing
        }
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    do {
                        if cancelled.withLock({ $0 }) { throw CancellationError() }
                        let server = try CodexAppServer(
                            executable: executable,
                            home: home,
                            path: directories.joined(separator: ":"),
                            cancelled: { cancelled.withLock { $0 } }
                        )
                        let result = Result {
                            try server.initialize()
                            return try operation(server)
                        }
                        server.stop()
                        continuation.resume(with: result)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    private static var searchDirectories: [String] {
        ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"] +
            (ProcessInfo.processInfo.environment["PATH"] ?? "")
                .split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
    }

    private static func findExecutable(_ directories: [String]) -> URL? {
        let bundled = [
            "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
            "/Applications/Codex.app/Contents/Resources/codex",
            "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex"
        ]
        let local = bundled.map { FileManager.default.homeDirectoryForCurrentUser.path + $0 }
        return (bundled + local + directories.map { $0 + "/codex" })
            .first(where: FileManager.default.isExecutableFile(atPath:))
            .map { URL(fileURLWithPath: $0) }
    }

    static func failure(for error: Error) -> AIUsageFailure {
        if let failure = error as? AIUsageFailure { return failure }
        if let error = error as? CodexAppServer.RPCError { return error.failure }
        return .unavailable
    }

    private struct AccountReply: Decodable {
        let account: CodexAccount?
    }
}
