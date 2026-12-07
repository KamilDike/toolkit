import Foundation
import Combine

@MainActor
final class AIUsageMonitor: ObservableObject {
    nonisolated static let refreshInterval: TimeInterval = 300

    struct Status {
        var account: CodexAccount?
        var plan: String?
        var buckets: [AIUsageBucket] = []
        var lastSuccess: Date?
        var error: AIUsageFailure?

        func isStale(at now: Date) -> Bool {
            guard let lastSuccess else { return false }
            return error != nil || now.timeIntervalSince(lastSuccess) > AIUsageMonitor.refreshInterval + 30
        }
    }

    struct SignIn {
        let accountID: UUID
        var code: CodexDeviceCode?
        var cancelling = false
    }

    @Published private(set) var accounts: [AIUsageAccount]
    @Published private(set) var statuses: [UUID: Status] = [:]
    @Published private(set) var refreshing: Set<UUID> = []
    @Published private(set) var signIn: SignIn?
    @Published private(set) var settingsError: String?
    @Published private(set) var authenticationErrors: [UUID: AIUsageFailure] = [:]
    private let store: AIUsageAccounts
    private let client: CodexUsageClient
    private var timer: Timer?
    private var loginTask: Task<Void, Never>?

    init(store: AIUsageAccounts = AIUsageAccounts(), client: CodexUsageClient = CodexUsageClient()) {
        self.store = store
        self.client = client
        accounts = store.load()
    }

    func start() {
        guard timer == nil else { return }
        refresh()
        let timer = Timer(timeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        timer.tolerance = 15
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func refresh() {
        for account in accounts {
            Task { await refresh(account.id) }
        }
    }

    func refresh(_ id: UUID) async {
        guard accounts.contains(where: { $0.id == id }), !isBusy(id) else { return }
        refreshing.insert(id)
        defer { refreshing.remove(id) }

        do {
            let home = try store.prepareHome(for: id)
            let reading = try await client.read(home: home)
            var status = statuses[id] ?? Status()
            if let previous = status.account,
               previous.email != reading.account.email || previous.workspaceName != reading.account.workspaceName {
                status = Status()
            }
            status.account = reading.account
            switch reading.limits {
            case .success(let limits):
                status.plan = limits.plan ?? reading.account.planType
                status.buckets = limits.buckets
                status.lastSuccess = Date()
                status.error = nil
            case .failure(let failure):
                status.plan = reading.account.planType ?? status.plan
                status.error = failure
            }
            statuses[id] = status
        } catch {
            statuses[id, default: Status()].error = CodexUsageClient.failure(for: error)
        }
    }

    func isBusy(_ id: UUID) -> Bool {
        refreshing.contains(id) || signIn?.accountID == id
    }

    func add(_ name: String) {
        let account = AIUsageAccount(name: name)
        updateAccounts(accounts + [account])
        if accounts.contains(account) { authenticate(account.id) }
    }

    func rename(_ id: UUID, to name: String) {
        guard let index = accounts.firstIndex(where: { $0.id == id }) else { return }
        var updated = accounts
        updated[index].name = name
        updateAccounts(updated)
    }

    func remove(_ id: UUID) {
        guard accounts.contains(where: { $0.id == id }) else { return }
        guard !isBusy(id) else {
            settingsError = "Wait for this account to finish refreshing, then try removing it again."
            return
        }
        do {
            try store.removeHome(for: id)
            updateAccounts(accounts.filter { $0.id != id })
            statuses[id] = nil
            authenticationErrors[id] = nil
        } catch {
            settingsError = error.localizedDescription
        }
    }

    func authenticate(_ id: UUID) {
        guard signIn == nil, !isBusy(id), accounts.contains(where: { $0.id == id }) else { return }
        settingsError = nil
        authenticationErrors[id] = nil
        signIn = SignIn(accountID: id)
        loginTask = Task { [self] in
            do {
                let home = try store.prepareHome(for: id)
                try await client.signIn(home: home) { [weak self] code in
                    Task { @MainActor in
                        guard self?.signIn?.accountID == id, self?.loginTask?.isCancelled == false else { return }
                        self?.signIn?.code = code
                    }
                }
                statuses[id] = nil
            } catch is CancellationError {
                // Check the account below in case Codex completed sign-in before cancellation.
            } catch {
                authenticationErrors[id] = CodexUsageClient.failure(for: error)
            }
            signIn = nil
            loginTask = nil
            Task { await refresh(id) }
        }
    }

    func cancelSignIn() {
        loginTask?.cancel()
        signIn?.code = nil
        signIn?.cancelling = true
    }

    private func updateAccounts(_ updated: [AIUsageAccount]) {
        do {
            try store.save(updated)
            accounts = updated
            settingsError = nil
        } catch {
            settingsError = "Couldn’t save account settings. Try again."
        }
    }
}
