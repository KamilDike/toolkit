import Foundation
@testable import MacTools
import XCTest

final class AIUsageIntegrationTests: XCTestCase {
    @MainActor
    func testIndependentSignInsPersistAcrossProcessesAndRemovalIsIsolated() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let personalHome = try fixture.store.prepareHome(for: fixture.personal.id)
        let workHome = try fixture.store.prepareHome(for: fixture.work.id)

        try await fixture.client.signIn(home: personalHome) { code in
            XCTAssertEqual(code.userCode, "TEST-CODE")
        }
        do {
            _ = try await fixture.client.read(home: workHome)
            XCTFail("Signing in to one home must leave the other signed out")
        } catch {
            XCTAssertEqual(error as? AIUsageFailure, .signedOut)
        }

        try await fixture.client.signIn(home: workHome) { _ in }
        let monitor = AIUsageMonitor(store: fixture.store, client: fixture.client)
        await refreshBoth(monitor, fixture)
        XCTAssertEqual(monitor.statuses[fixture.personal.id]?.account?.email, "personal@example.test")
        XCTAssertEqual(monitor.statuses[fixture.work.id]?.account?.email, "work@example.test")
        XCTAssertEqual(monitor.statuses[fixture.work.id]?.buckets.first?.windows.first?.percentUsed, 32)
        XCTAssertEqual(try files.attributesOfItem(atPath: personalHome.path)[.posixPermissions] as? Int, 0o700)

        monitor.rename(fixture.work.id, to: "Office")
        monitor.remove(fixture.personal.id)
        XCTAssertFalse(files.fileExists(atPath: personalHome.path))
        XCTAssertEqual(fixture.store.load().map(\.name), ["Office"])
        let reopened = AIUsageMonitor(store: fixture.store, client: fixture.client)
        await reopened.refresh(fixture.work.id)
        XCTAssertEqual(reopened.statuses[fixture.work.id]?.account?.email, "work@example.test")
    }

    @MainActor
    func testRefreshDeduplicatesAndPreservesPreviousUsageWhenAnAccountTimesOut() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let personalHome = try fixture.store.prepareHome(for: fixture.personal.id)
        let workHome = try fixture.store.prepareHome(for: fixture.work.id)
        try await fixture.client.signIn(home: personalHome) { _ in }
        try await fixture.client.signIn(home: workHome) { _ in }
        let monitor = AIUsageMonitor(store: fixture.store, client: fixture.client)
        await refreshBoth(monitor, fixture)
        let previous = try XCTUnwrap(monitor.statuses[fixture.personal.id])
        try Data().write(to: personalHome.appendingPathComponent("timeout"))
        try Data().write(to: workHome.appendingPathComponent("new-usage"))

        async let first: Void = monitor.refresh(fixture.personal.id)
        async let duplicate: Void = monitor.refresh(fixture.personal.id)
        async let other: Void = monitor.refresh(fixture.work.id)
        _ = await (first, duplicate, other)

        let stale = try XCTUnwrap(monitor.statuses[fixture.personal.id])
        XCTAssertEqual(stale.error, .timeout)
        XCTAssertEqual(stale.lastSuccess, previous.lastSuccess)
        XCTAssertEqual(stale.buckets, previous.buckets)
        XCTAssertTrue(stale.isStale(at: Date()))
        XCTAssertNil(monitor.statuses[fixture.work.id]?.error)
        XCTAssertEqual(monitor.statuses[fixture.work.id]?.buckets.first?.windows.first?.percentUsed, 73)
        let requests = try String(contentsOf: personalHome.appendingPathComponent("reads"), encoding: .utf8)
        XCTAssertEqual(requests.split(separator: "\n").count, 2)

        try files.removeItem(at: personalHome.appendingPathComponent("timeout"))
        try Data().write(to: personalHome.appendingPathComponent("unauthorized"))
        await monitor.refresh(fixture.personal.id)
        XCTAssertEqual(monitor.statuses[fixture.personal.id]?.error, .signedOut)
        XCTAssertEqual(monitor.statuses[fixture.personal.id]?.lastSuccess, previous.lastSuccess)
    }

    func testStorageRejectsRedirectedAccountHome() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let personal = try fixture.store.prepareHome(for: fixture.personal.id)
        let work = try fixture.store.prepareHome(for: fixture.work.id)
        try files.removeItem(at: personal)
        try files.createSymbolicLink(at: personal, withDestinationURL: work)
        XCTAssertThrowsError(try fixture.store.prepareHome(for: fixture.personal.id)) { error in
            XCTAssertEqual(error as? AIUsageFailure, .storage)
        }
    }

    func testStorageRejectsRedirectedCredentialFile() throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let personal = try fixture.store.prepareHome(for: fixture.personal.id)
        let work = try fixture.store.prepareHome(for: fixture.work.id)
        let original = work.appendingPathComponent("auth.json")
        try Data().write(to: original)
        try files.createSymbolicLink(at: personal.appendingPathComponent("auth.json"), withDestinationURL: original)
        XCTAssertThrowsError(try fixture.store.prepareHome(for: fixture.personal.id)) { error in
            XCTAssertEqual(error as? AIUsageFailure, .storage)
        }
    }

    private var files: FileManager { .default }

    @MainActor
    private func refreshBoth(_ monitor: AIUsageMonitor, _ fixture: Fixture) async {
        async let personal: Void = monitor.refresh(fixture.personal.id)
        async let work: Void = monitor.refresh(fixture.work.id)
        _ = await (personal, work)
    }

    private struct Fixture {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let defaultsName = "MacTools.AIUsageTests.\(UUID())"
        let store: AIUsageAccounts
        let client: CodexUsageClient
        let personal = AIUsageAccount(name: "Personal")
        let work = AIUsageAccount(name: "Work")

        init() throws {
            let defaults = try XCTUnwrap(UserDefaults(suiteName: defaultsName))
            store = AIUsageAccounts(defaults: defaults, root: root.appendingPathComponent("accounts"))
            let executable = root.appendingPathComponent("codex-fixture")
            client = CodexUsageClient(executable: executable, requestTimeout: .milliseconds(500))
            try store.save([personal, work])
            for account in [personal, work] {
                let home = try store.prepareHome(for: account.id)
                try account.name.lowercased().write(to: home.appendingPathComponent("identity"), atomically: true, encoding: .utf8)
            }
            try Self.server.write(to: executable, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        }

        func cleanUp() {
            UserDefaults(suiteName: defaultsName)?.removePersistentDomain(forName: defaultsName)
            try? FileManager.default.removeItem(at: root)
        }

        private static let server = #"""
        #!/bin/sh
        [ "$HOME" = "$CODEX_HOME" ] && [ "$PWD" -ef "$CODEX_HOME" ] || exit 1
        [ "$1" = app-server ] && [ "$3" = 'cli_auth_credentials_store="file"' ] || exit 1
        [ -z "$OPENAI_API_KEY$CODEX_ACCESS_TOKEN" ] || exit 1

        respond() { printf '{"id":%s,"result":%s}\n' "$id" "$1"; }
        while IFS= read -r line; do
            id=$(printf '%s\n' "$line" | sed -En 's/.*"id":([0-9]+).*/\1/p')
            case "$line" in
                *'"initialize"'*) respond '{}' ;;
                *'"account/login/start"'*)
                    case "$line" in *'"chatgptDeviceCode"'*) ;; *) exit 1 ;; esac
                    umask 077
                    cat identity > auth.json
                    printf '%s\n' '{"method":"account/login/completed","params":{"loginId":"login","success":true}}'
                    respond '{"type":"chatgptDeviceCode","loginId":"login","verificationUrl":"https://auth.openai.com/codex/device","userCode":"TEST-CODE"}'
                    ;;
                *'"account/read"'*)
                    if [ -f auth.json ]; then
                        respond "{\"account\":{\"type\":\"chatgpt\",\"email\":\"$(cat auth.json)@example.test\",\"planType\":\"plus\"}}"
                    else
                        respond '{"account":null}'
                    fi
                    ;;
                *'"account/rateLimits/read"'*)
                    echo read >> reads
                    [ ! -f timeout ] || continue
                    if [ -f unauthorized ]; then
                        printf '{"id":%s,"error":{"code":-32600,"message":"401 Unauthorized"}}\n' "$id"
                    else
                        used=32
                        [ ! -f new-usage ] || used=73
                        respond "{\"rateLimits\":{\"primary\":{\"usedPercent\":$used,\"windowDurationMins\":300}}}"
                    fi
                    ;;
            esac
        done
        """#
    }
}
