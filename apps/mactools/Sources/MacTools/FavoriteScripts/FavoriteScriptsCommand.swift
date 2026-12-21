import Foundation

enum FavoriteScriptsCommand {
    static func run(_ arguments: [String]) -> Int32 {
        let usage = """
            Usage: mactools favorite add <script-path> [--icon <sf-symbol>] [--description <text>] [--toggle | --once]
            Re-add a script to update its details. Pass an empty value to clear a field.
            """
        if [["--help"], ["-h"], ["favorite", "add", "--help"], ["favorite", "add", "-h"]].contains(arguments) {
            print(usage)
            return 0
        }
        guard arguments.count >= 3, arguments.prefix(2).elementsEqual(["favorite", "add"]) else {
            fputs(usage + "\n", stderr)
            return 2
        }
        var metadata: [String: String] = [:]
        var toggle: Bool?
        var options = arguments.dropFirst(3).makeIterator()
        while let option = options.next() {
            if ["--toggle", "--once"].contains(option), toggle == nil {
                toggle = option == "--toggle"
                continue
            }
            guard ["--icon", "--description"].contains(option), metadata[option] == nil,
                  let value = options.next(), !["--icon", "--description", "--toggle", "--once"].contains(value) else {
                fputs(usage + "\n", stderr)
                return 2
            }
            metadata[option] = value
        }

        let path = (arguments[2] as NSString).expandingTildeInPath
        let script = URL(fileURLWithPath: path).standardizedFileURL
        let configURL = MacToolsConfiguration.fileURL
        do {
            let configuration = try MacToolsConfiguration.load(from: configURL)
            guard configuration.enabledFeatures.contains(.favoriteScripts) else {
                fputs("Favorite Scripts is disabled. Add favoriteScripts to enabledFeatures in \(configURL.path).\n", stderr)
                return 1
            }
        } catch {
            fputs("Could not load \(configURL.path). Fix the configuration and run the command again. \(error.localizedDescription)\n", stderr)
            return 1
        }

        do {
            let result = try FavoriteScriptsStore().add(script, icon: metadata["--icon"], description: metadata["--description"], toggle: toggle)
            print("\(result.rawValue): \(script.path)")
            return 0
        } catch {
            fputs("Could not add \(script.path). \(error.localizedDescription)\n", stderr)
            return 1
        }
    }
}
