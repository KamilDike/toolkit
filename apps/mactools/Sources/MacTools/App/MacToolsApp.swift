import AppKit
import ApplicationServices

@main
enum MacToolsApp {
    static func main() {
        if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--supervise" {
            let job = ToggleScript(script: URL(fileURLWithPath: CommandLine.arguments[2]))
            do {
                exit(try job.supervise())
            } catch {
                fputs("Check whether this favorite is already running. \(error.localizedDescription)\n", stderr)
                exit(1)
            }
        }
        if CommandLine.arguments.dropFirst().first == "--cli" {
            exit(FavoriteScriptsCommand.run(Array(CommandLine.arguments.dropFirst(2))))
        }
        if CommandLine.arguments.contains("--diagnose") {
            print("Accessibility: \(AXIsProcessTrusted() ? "granted" : "missing")")
            print("App: \(Bundle.main.bundleURL.path)")
            return
        }
        let application = NSApplication.shared
        let delegate = AppDelegate(configurationURL: MacToolsConfiguration.fileURL)
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        application.run()
        _ = delegate
    }
}
