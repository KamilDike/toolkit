import SwiftUI

struct AIUsageSettingsView: View {
    @ObservedObject var monitor: AIUsageMonitor
    @State private var editing: AIUsageAccount?
    @State private var name = ""
    @State private var showsEditor = false
    @State private var removing: AIUsageAccount?

    private var cleanedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Accounts").font(.headline)
                    Spacer()
                    Button("Add Account…") { edit(nil) }
                        .disabled(monitor.signIn != nil)
                }

                ForEach(monitor.accounts) { account in
                    accountRow(account)
                    if account.id != monitor.accounts.last?.id { Divider() }
                }

                if let error = monitor.settingsError {
                    Label(error, systemImage: "exclamationmark.circle")
                        .font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .alert(editing == nil ? "Add ChatGPT Account" : "Rename Account", isPresented: $showsEditor) {
            TextField("Account name", text: $name)
            Button(editing == nil ? "Add and Sign In" : "Save") {
                if let editing {
                    monitor.rename(editing.id, to: cleanedName)
                } else {
                    monitor.add(cleanedName)
                }
            }
            .disabled(cleanedName.isEmpty)
            Button("Cancel", role: .cancel) {}
        }
        .alert("Remove Account?", isPresented: Binding(
            get: { removing != nil },
            set: { if !$0 { removing = nil } }
        ), presenting: removing) { account in
            Button("Remove", role: .destructive) { monitor.remove(account.id) }
            Button("Cancel", role: .cancel) {}
        } message: { account in
            Text("Remove \(account.name) and delete its local Codex credentials from MacTools?")
        }
    }

    private func accountRow(_ account: AIUsageAccount) -> some View {
        let status = monitor.statuses[account.id]
        return VStack(alignment: .leading, spacing: 8) {
            Text(account.name).fontWeight(.medium)
            if let email = status?.account?.email {
                Text(email).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
            if let workspace = status?.account?.workspaceName {
                Text(workspace).font(.caption).foregroundStyle(.secondary)
            }
            if let signIn = monitor.signIn, signIn.accountID == account.id {
                signInControls(signIn)
            } else {
                if let error = monitor.authenticationErrors[account.id] ?? status?.error {
                    Text(error.localizedDescription).font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Button(status?.account == nil ? "Sign In…" : "Sign In Again…") {
                        monitor.authenticate(account.id)
                    }
                    .disabled(monitor.signIn != nil || monitor.isBusy(account.id))
                    Button("Rename…") { edit(account) }
                    Button("Remove…") { removing = account }
                        .disabled(monitor.isBusy(account.id))
                }
            }
        }
    }

    private func signInControls(_ signIn: AIUsageMonitor.SignIn) -> some View {
        let code = signIn.code
        return VStack(alignment: .leading, spacing: 8) {
            if let code {
                Text("Sign in with the ChatGPT account you want to monitor, then enter this code.")
                Text(code.userCode)
                    .font(.body.monospaced().weight(.semibold))
                    .textSelection(.enabled)
                    .accessibilityLabel("Device code \(code.userCode)")
            } else {
                Text(signIn.cancelling ? "Cancelling sign-in…" : "Contacting ChatGPT…").foregroundStyle(.secondary)
            }
            HStack {
                if let code {
                    Link("Open ChatGPT Sign-In", destination: code.verificationUrl)
                }
                Button("Cancel Sign-In", action: monitor.cancelSignIn)
                    .disabled(signIn.cancelling)
            }
        }
        .font(.callout)
    }

    private func edit(_ account: AIUsageAccount?) {
        editing = account
        name = account?.name ?? ""
        showsEditor = true
    }
}
