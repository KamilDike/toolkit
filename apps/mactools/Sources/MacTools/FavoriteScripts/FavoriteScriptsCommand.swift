import Foundation

enum FavoriteScriptsCommand {
    static func run(_ arguments: [String]) -> Int32 {
        let usage = "Usage: mactools favorite add <script-path>"
        if arguments == ["--help"] || arguments == ["-h"] {
            print(usage)
            return 0
        }
        guard arguments.count == 3, arguments[0] == "favorite", arguments[1] == "add" else {
            fputs(usage + "\n", stderr)
            return 2
        }

        let path = (arguments[2] as NSString).expandingTildeInPath
        let script = URL(fileURLWithPath: path).standardizedFileURL
        do {
            let added = try FavoriteScriptsStore().add(script)
            let result = added ? "Added to Favorite Scripts" : "Already in Favorite Scripts"
            print("\(result): \(script.path)")
            return 0
        } catch {
            fputs("Could not add \(script.path). \(error.localizedDescription)\n", stderr)
            return 1
        }
    }
}
