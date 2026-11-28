import AppKit
import ApplicationServices

@main
enum MacToolsApp {
    static func main() {
        if CommandLine.arguments.contains("--diagnose") {
            print("Accessibility: \(AXIsProcessTrusted() ? "granted" : "missing")")
            print("App: \(Bundle.main.bundleURL.path)")
            return
        }
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        application.run()
        _ = delegate
    }
}
