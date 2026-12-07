import SwiftUI

struct AIUsageView: View {
    @ObservedObject var monitor: AIUsageMonitor
    @State private var showsSettings = false

    var body: some View {
        VStack(spacing: 0) {
            if showsSettings {
                AIUsageSettingsView(monitor: monitor)
            } else if monitor.accounts.isEmpty {
                VStack(spacing: 12) {
                    Text("Add a ChatGPT account to see its Codex usage.")
                        .foregroundStyle(.secondary)
                    Button("Account Settings…") { showsSettings = true }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                ScrollView {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(monitor.accounts) { account in
                                AIUsageAccountView(
                                    account: account,
                                    status: monitor.statuses[account.id],
                                    refreshing: monitor.refreshing.contains(account.id),
                                    signingIn: monitor.signIn?.accountID == account.id,
                                    signInError: monitor.authenticationErrors[account.id],
                                    now: context.date
                                )
                                if account.id != monitor.accounts.last?.id { Divider() }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                    }
                }
            }

            Divider()
            HStack {
                if !showsSettings {
                    Button("Refresh", action: monitor.refresh)
                        .keyboardShortcut("r", modifiers: .command)
                        .disabled(monitor.accounts.isEmpty || monitor.accounts.allSatisfy { monitor.isBusy($0.id) })
                }
                Spacer()
                Button(showsSettings ? "Done" : "Settings") { showsSettings.toggle() }
                    .keyboardShortcut(",", modifiers: .command)
            }
            .padding(12)
        }
        .frame(minWidth: 380, minHeight: 280)
    }
}

private struct AIUsageAccountView: View {
    let account: AIUsageAccount
    let status: AIUsageMonitor.Status?
    let refreshing: Bool
    let signingIn: Bool
    let signInError: AIUsageFailure?
    let now: Date

    private var buckets: [AIUsageBucket] { status?.buckets ?? [] }

    private var title: String {
        guard let plan = status?.plan, !plan.isEmpty, plan != "unknown" else {
            return status?.account == nil ? account.name : "\(account.name) · Plan unavailable"
        }
        return "\(account.name) · \(displayPlan(plan))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                if refreshing {
                    ProgressView().controlSize(.small).accessibilityLabel("Refreshing \(account.name)")
                }
            }

            ForEach(buckets) { bucket in
                if bucket.id != "codex" {
                    Text(bucket.name ?? bucket.id).font(.subheadline.weight(.medium))
                }
                ForEach(Array(bucket.windows.enumerated()), id: \.offset) { _, window in
                    windowRow(window)
                }
            }

            if signingIn {
                Text("Sign-in in progress · Open Settings to continue.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if let error = signInError ?? status?.error {
                Label(error.localizedDescription, systemImage: "exclamationmark.circle")
                    .font(.caption)
            } else if buckets.isEmpty {
                Text(status?.lastSuccess != nil ? "Codex returned no supported usage windows." :
                        (refreshing ? "Checking usage…" : "Usage is unavailable. Sign in or refresh."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let time = status?.lastSuccess {
                let formatted = time.formatted(date: .abbreviated, time: .shortened)
                Text(status?.isStale(at: now) == true
                     ? "Stale data · Last updated \(formatted)"
                     : "Last updated \(formatted)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func windowRow(_ window: AIUsageWindow) -> some View {
        let label = windowLabel(window.minutes)
        let usage = "\(window.percentUsed)% used · \(window.remainingPercent)% left"
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).fontWeight(.medium)
                Spacer()
                Text(usage).monospacedDigit()
            }
            ProgressView(value: Double(window.percentUsed), total: 100)
                .accessibilityLabel(label)
                .accessibilityValue(usage)
            Text(resetLabel(window.reset))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .font(.callout)
    }

    private func windowLabel(_ minutes: Int?) -> String {
        guard let minutes, minutes > 0 else { return "Usage window" }
        if minutes == 10_080 { return "Weekly" }
        if minutes.isMultiple(of: 1440) { return "\(minutes / 1440)d" }
        if minutes.isMultiple(of: 60) { return "\(minutes / 60)h" }
        return "\(minutes)m"
    }

    private func resetLabel(_ reset: Date?) -> String {
        guard let reset else { return "Reset time unavailable" }
        let seconds = reset.timeIntervalSince(now)
        guard seconds > 0 else { return "Reset time passed · Refresh for current usage" }
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.maximumUnitCount = 2
        formatter.allowedUnits = seconds >= 86_400 ? [.day, .hour] : [.hour, .minute]
        let time = formatter.string(from: max(seconds, 60)) ?? "1m"
        return "Resets in \(time)"
    }

    private func displayPlan(_ plan: String) -> String {
        if plan == "prolite" { return "Pro Lite" }
        return plan.replacingOccurrences(of: "_", with: " ").capitalized
    }
}
