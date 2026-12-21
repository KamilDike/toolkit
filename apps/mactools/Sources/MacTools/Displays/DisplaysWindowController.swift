import SwiftUI

final class DisplaysWindowController: NSObject {
    private let model = DisplaysModel()
    private var window: NSWindow?

    func install(in menu: NSMenu) {
        let item = NSMenuItem(title: "Displays…", action: #selector(show), keyEquivalent: "")
        item.target = self
        menu.addItem(item)
    }

    @objc private func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 410, height: 245),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "Displays"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: DisplaysView(model: model))
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        model.refresh()
    }
}

private struct DisplaysView: View {
    @ObservedObject var model: DisplaysModel
    @State private var draftBrightness = 50.0
    @State private var editingBrightness = false
    @State private var pendingInput: DDCInput?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !model.displays.isEmpty {
                Picker("Display", selection: Binding(get: { model.selectedID }, set: { id in
                    if let id { model.select(id) }
                })) {
                    ForEach(model.displays) { display in
                        Text(display.name).tag(Optional(display.id))
                    }
                }
                .disabled(model.busy)
            }

            if model.brightness != nil {
                HStack {
                    Slider(value: $draftBrightness, in: 0...100, step: 1) {
                        Text("Brightness")
                    } onEditingChanged: { editing in
                        editingBrightness = editing
                        if !editing { model.setBrightness(Int(draftBrightness)) }
                    }
                    Text("\(Int(draftBrightness))%").monospacedDigit().frame(width: 42, alignment: .trailing)
                }
                .disabled(model.busy)
                .onAppear { draftBrightness = Double(model.brightness ?? 50) }
                .onChange(of: model.busy) { busy in
                    if !busy, let value = model.brightness { draftBrightness = Double(value) }
                }
                .task(id: Int(draftBrightness)) {
                    guard !editingBrightness else { return }
                    do { try await Task.sleep(nanoseconds: 250_000_000) }
                    catch { return }
                    model.setBrightness(Int(draftBrightness))
                }
                .onChange(of: model.brightness) { value in
                    if let value { draftBrightness = Double(value) }
                }
            }

            if let display = model.selected, let activeInput = model.activeInput {
                Picker("Input", selection: Binding(get: { activeInput }, set: { pendingInput = $0 })) {
                    ForEach(display.inputs) { input in
                        Text(input.name).tag(input)
                    }
                }
                .disabled(model.busy)
            }

            if !model.status.isEmpty {
                Text(model.status).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
            HStack {
                if model.busy {
                    ProgressView().controlSize(.small).accessibilityLabel("Reading display")
                }
                Spacer()
                Button("Refresh") { model.refresh() }
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(model.busy)
            }
        }
        .padding(20)
        .frame(minWidth: 410, minHeight: 245)
        .alert("Switch Monitor Input?", isPresented: Binding(
            get: { pendingInput != nil },
            set: { if !$0 { pendingInput = nil } }
        ), presenting: pendingInput) { input in
            Button("Cancel", role: .cancel) {}
            Button("Switch to \(input.name)") { model.switchInput(to: input) }
        } message: { _ in
            Text("You may need the monitor’s input button to switch back to the Mac.")
        }
    }
}
