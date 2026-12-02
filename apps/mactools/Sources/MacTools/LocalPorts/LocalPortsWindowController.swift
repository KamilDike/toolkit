import SwiftUI

final class LocalPortsWindowController: NSObject {
    private let model = LocalPortsModel()
    private var window: NSWindow?

    func install(in menu: NSMenu) {
        let item = NSMenuItem(title: "Local Ports…", action: #selector(show), keyEquivalent: "")
        item.target = self
        menu.addItem(item)
    }

    @objc private func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 820, height: 440),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.title = "Local Ports"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: LocalPortsView(model: model))
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        model.refresh()
    }
}

private final class LocalPortsModel: ObservableObject {
    @Published private(set) var ports: [LocalPort] = []
    @Published private(set) var busy = false
    @Published private(set) var status = ""

    func refresh() {
        perform { ("", try LocalPortScanner.scan()) }
    }

    func stop(_ port: LocalPort) {
        perform {
            try LocalPortScanner.stop(port)
            // Give the process a moment to handle SIGTERM before reading its sockets.
            Thread.sleep(forTimeInterval: 0.3)
            let ports = try LocalPortScanner.scan()
            let stillListening = ports.contains { $0.id.pid == port.id.pid && $0.identity == port.identity }
            let message = stillListening
                ? "Stop requested. Refresh to check if \(port.processName) has exited."
                : "\(port.processName) (PID \(port.id.pid)) no longer has a listed port."
            return (message, ports)
        }
    }

    private func perform(_ work: @escaping () throws -> (String, [LocalPort])) {
        guard !busy else { return }
        busy = true
        status = ""
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            let result = Result { try work() }
            DispatchQueue.main.async { [self] in
                switch result {
                case .success(let (message, ports)):
                    self.ports = ports
                    status = message
                case .failure(let error):
                    self.ports = []
                    status = error.localizedDescription
                }
                busy = false
            }
        }
    }
}

private struct LocalPortsView: View {
    @ObservedObject var model: LocalPortsModel
    @State private var selection: LocalPort.ID?
    @State private var pendingStop: LocalPort?
    @State private var showingConfirmation = false

    private var selectedPort: LocalPort? {
        model.ports.first { $0.id == selection }
    }

    var body: some View {
        VStack(spacing: 0) {
            Table(model.ports, selection: $selection) {
                TableColumn("Port") { port in
                    Text(String(port.id.port)).monospacedDigit()
                }
                .width(65)
                TableColumn("Protocol") { Text($0.id.transport.rawValue) }
                    .width(75)
                TableColumn("Project") { port in
                    if let label = port.project?.label {
                        Text(label).lineLimit(1)
                    } else {
                        Text("—")
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Project unavailable")
                    }
                }
                .width(min: 140, ideal: 220)
                TableColumn("Process", value: \.processName)
                    .width(min: 95, ideal: 130)
                TableColumn("PID") { port in
                    Text(String(port.id.pid)).monospacedDigit()
                }
                .width(65)
                TableColumn("Local Address") { Text($0.id.address) }
                    .width(min: 105, ideal: 140)
            }
            .overlay {
                if model.ports.isEmpty && !model.busy && model.status.isEmpty {
                    Text("No local ports found").foregroundStyle(.secondary)
                }
            }
            Divider()
            if let directory = selectedPort?.project?.workingDirectory {
                HStack {
                    Text("Working Directory").foregroundStyle(.secondary)
                    Text((directory as NSString).abbreviatingWithTildeInPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .help(directory)
                    Spacer(minLength: 0)
                }
                .font(.caption)
                .padding(.horizontal, 12)
                .padding(.top, 10)
            }
            HStack(spacing: 12) {
                Button("Refresh", action: model.refresh)
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(model.busy)
                if model.busy {
                    ProgressView().controlSize(.small).accessibilityLabel("Updating local ports")
                } else if !model.status.isEmpty {
                    Text(model.status).foregroundStyle(.secondary)
                } else if let port = selectedPort, !LocalPortScanner.canStop(port) {
                    Text("This process can’t be stopped here.").foregroundStyle(.secondary)
                } else {
                    let count = model.ports.count
                    Text(count == 1 ? "1 endpoint" : "\(count) endpoints").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Stop Process…") {
                    pendingStop = selectedPort
                    showingConfirmation = pendingStop != nil
                }
                .disabled(model.busy || selectedPort.map(LocalPortScanner.canStop) != true)
            }
            .padding(12)
        }
        .frame(minWidth: 640, minHeight: 270)
        .onChange(of: model.ports) { ports in
            if !ports.contains(where: { $0.id == selection }) {
                selection = nil
            }
        }
        .alert("Stop Process?", isPresented: $showingConfirmation, presenting: pendingStop) { port in
            Button("Stop Process", role: .destructive) { model.stop(port) }
            Button("Cancel", role: .cancel) {}
        } message: { port in
            if let label = port.project?.label {
                Text("Stop \(port.processName) (PID \(port.id.pid)) in \(label)? All services from this process may stop.")
            } else {
                Text("Stop \(port.processName) (PID \(port.id.pid))? All services from this process may stop.")
            }
        }
    }
}
