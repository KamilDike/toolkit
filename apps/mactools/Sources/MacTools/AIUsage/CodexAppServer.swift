import Foundation

// A short-lived JSONL session. The caller owns it on a background worker.
final class CodexAppServer {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let cancelled: () -> Bool
    private var buffer = Data()
    private var nextID = 0
    private var earlyLoginCompletion: LoginNotification.Completion?

    init(executable: URL, home: URL, path: String, cancelled: @escaping () -> Bool) throws {
        self.cancelled = cancelled
        process.executableURL = executable
        process.arguments = ["app-server", "-c", "cli_auth_credentials_store=\"file\""]
        process.currentDirectoryURL = home
        // Explicit allowlist keeps inherited API keys, tokens and Codex overrides out.
        process.environment = [
            "HOME": home.path,
            "CODEX_HOME": home.path,
            "TMPDIR": FileManager.default.temporaryDirectory.path,
            "PATH": path
        ]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        // A child can exit between requests. A broken pipe must fail the request, not MacTools.
        guard fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) != -1 else {
            throw AIUsageFailure.cliUnavailable
        }
        do {
            try process.run()
        } catch {
            throw AIUsageFailure.cliUnavailable
        }
    }

    func initialize() throws {
        let _: EmptyReply = try request("initialize", params: [
            "clientInfo": ["name": "mactools", "title": "MacTools", "version": "0.1.0"]
        ])
        try send(["method": "initialized"])
    }

    func request<T: Decodable>(
        _ method: String,
        params: [String: Any] = [:],
        timeout: Duration = .seconds(15)
    ) throws -> T {
        nextID += 1
        let requestID = nextID
        try send(["id": requestID, "method": method, "params": params])
        let deadline = ContinuousClock.now.advanced(by: timeout)
        let decoder = JSONDecoder()
        while true {
            let line = try nextLine(until: deadline)
            guard (try? decoder.decode(Header.self, from: line))?.id == requestID else {
                if method == "account/login/start",
                   let notification = try? decoder.decode(LoginNotification.self, from: line),
                   notification.method == "account/login/completed" {
                    earlyLoginCompletion = notification.params
                }
                continue
            }
            let reply = try decoder.decode(Reply<T>.self, from: line)
            if let error = reply.error { throw error }
            guard let result = reply.result else { throw AIUsageFailure.unavailable }
            return result
        }
    }

    func waitForLogin(_ loginID: String) throws {
        if let completion = earlyLoginCompletion, completion.loginId == loginID {
            guard completion.success else { throw AIUsageFailure.loginFailed }
            return
        }
        let deadline = ContinuousClock.now.advanced(by: .seconds(900))
        let decoder = JSONDecoder()
        while true {
            let line = try nextLine(until: deadline)
            guard let notification = try? decoder.decode(LoginNotification.self, from: line),
                  notification.method == "account/login/completed",
                  notification.params.loginId == loginID else { continue }
            guard notification.params.success else { throw AIUsageFailure.loginFailed }
            return
        }
    }

    func stop() {
        try? input.fileHandleForWriting.close()
        if waitForExit(milliseconds: 100) { return }
        process.terminate()
        if waitForExit(milliseconds: 200) { return }
        Darwin.kill(process.processIdentifier, SIGKILL)
        process.waitUntilExit()
    }

    private func waitForExit(milliseconds: Int) -> Bool {
        let deadline = ContinuousClock.now.advanced(by: .milliseconds(milliseconds))
        while process.isRunning && ContinuousClock.now < deadline {
            Thread.sleep(forTimeInterval: 0.01)
        }
        return !process.isRunning
    }

    private func send(_ message: [String: Any]) throws {
        if cancelled() { throw CancellationError() }
        var data = try JSONSerialization.data(withJSONObject: message, options: .withoutEscapingSlashes)
        data.append(0x0A)
        try input.fileHandleForWriting.write(contentsOf: data)
    }

    private func nextLine(until deadline: ContinuousClock.Instant) throws -> Data {
        while true {
            if cancelled() { throw CancellationError() }
            let remaining = ContinuousClock.now.duration(to: deadline)
            guard remaining > .zero else { throw AIUsageFailure.timeout }
            if let newline = buffer.firstIndex(of: 0x0A) {
                let line = Data(buffer[..<newline])
                buffer.removeFirst(line.count + 1)
                return line
            }

            var descriptor = pollfd(fd: output.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
            let milliseconds = Int32(min(250, (remaining / .milliseconds(1)).rounded(.up)))
            let status = poll(&descriptor, 1, milliseconds)
            if status < 0 && errno == EINTR { continue }
            guard status >= 0 else { throw AIUsageFailure.unavailable }
            if status == 0 { continue }

            var bytes = [UInt8](repeating: 0, count: 8192)
            let count = read(descriptor.fd, &bytes, bytes.count)
            if count < 0 && errno == EINTR { continue }
            guard count > 0 else { throw AIUsageFailure.unavailable }
            buffer.append(contentsOf: bytes.prefix(count))
            guard buffer.count <= 4 * 1024 * 1024 else { throw AIUsageFailure.unavailable }
        }
    }

    private struct Header: Decodable { let id: Int? }
    private struct EmptyReply: Decodable {}
    private struct Reply<T: Decodable>: Decodable {
        let result: T?
        let error: RPCError?
    }

    private struct LoginNotification: Decodable {
        let method: String
        let params: Completion

        struct Completion: Decodable {
            let loginId: String?
            let success: Bool
        }
    }

    struct RPCError: Error, Decodable {
        let code: Int
        let message: String

        var failure: AIUsageFailure {
            let detail = message.lowercased()
            if detail.contains("no snapshots returned") { return .noUsage }
            if code == -32601 || code == -32602 { return .unsupported }
            if ["authentication required", "401 unauthorized", "token expired", "refresh token",
                "sign in again", "log in again"].contains(where: { detail.contains($0) }) {
                return .signedOut
            }
            return .unavailable
        }
    }
}
