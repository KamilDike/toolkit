import AppKit
import Darwin
import Foundation

struct FavoriteScriptsStore {
    private let key = "favoriteScripts"
    private let domain = (Bundle.main.bundleIdentifier ?? "com.local.MacTools") as CFString
    private let lockURL = URL.applicationSupportDirectory.appendingPathComponent("MacTools/favorites.lock")

    func scripts() throws -> [FavoriteScript] {
        try synchronize()
        return entries()
    }

    @discardableResult
    func add(_ url: URL, icon: String? = nil, description: String? = nil, toggle: Bool? = nil) throws -> AddResult {
        let script = url.standardizedFileURL
        guard FavoriteScript.isRunnable(script) else {
            throw Failure(message: "Choose an existing executable file. To make a script executable, run chmod +x on the file, then try again.")
        }
        if let icon = Self.normalized(icon), FavoriteScript.image(for: icon) == nil {
            throw Failure(message: "“\(icon)” isn’t available as an SF Symbol. Use a symbol name such as terminal or leave the icon blank.")
        }
        return try update { entries in
            let index = entries.firstIndex { $0.path == script.path }
            let existing = index.map { entries[$0] }
            let favorite = FavoriteScript(
                path: script.path,
                icon: Self.normalized(icon ?? existing?.icon),
                description: Self.normalized(description ?? existing?.description),
                toggle: toggle ?? existing?.toggle ?? false
            )
            if let index {
                guard favorite != existing else { return .unchanged }
                entries[index] = favorite
                return .updated
            }
            entries.append(favorite)
            return .added
        }
    }

    func remove(_ script: URL) throws {
        try update { $0.removeAll { $0.path == script.path } }
    }

    private static func normalized(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func entries() -> [FavoriteScript] {
        if let records = CFPreferencesCopyValue(key as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            as? [[String: String]] {
            return records.compactMap { record in
                guard let path = record["path"] else { return nil }
                return FavoriteScript(path: path, icon: record["icon"], description: record["description"], toggle: record["toggle"] == "true")
            }
        }
        let paths = CFPreferencesCopyValue("favoriteScriptPaths" as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            as? [String] ?? []
        return paths.map { FavoriteScript(path: $0, icon: nil, description: nil) }
    }

    private func update<Result>(_ edit: (inout [FavoriteScript]) -> Result) throws -> Result {
        // The menu and CLI can both edit the same preference. Lock the entire read-modify-write.
        try FileManager.default.createDirectory(at: lockURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = open(lockURL.path, O_CREAT | O_CLOEXEC | O_RDWR, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { throw lockError() }
        defer { close(descriptor) }
        while flock(descriptor, LOCK_EX) != 0 {
            if errno != EINTR { throw lockError() }
        }
        try synchronize()
        let existing = entries()
        var updated = existing
        let result = edit(&updated)
        guard updated != existing else { return result }
        let records = updated.map { ["path": $0.path, "icon": $0.icon, "description": $0.description, "toggle": $0.toggle ? "true" : nil].compactMapValues { $0 } }
        CFPreferencesSetValue(key as CFString, records as CFArray, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        try synchronize()
        return result
    }

    private func synchronize() throws {
        guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) else {
            throw Failure(message: "macOS couldn’t access the MacTools preferences. Try again.")
        }
    }

    private func lockError() -> Failure {
        let detail = String(cString: strerror(errno))
        return Failure(message: "Couldn’t open the MacTools favorites lock in Application Support. \(detail)")
    }

    private struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    enum AddResult: String {
        case added = "Added to Favorite Scripts"
        case updated = "Updated in Favorite Scripts"
        case unchanged = "Already in Favorite Scripts"
    }
}

struct FavoriteScript: Equatable {
    let path: String
    let icon: String?
    let description: String?

    var toggle = false

    var url: URL { URL(fileURLWithPath: path) }
    var name: String { url.lastPathComponent }

    static func image(for symbol: String) -> NSImage? {
        NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
    }

    static func isRunnable(_ script: URL) -> Bool {
        let resolved = script.resolvingSymlinksInPath()
        return (try? resolved.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
            && FileManager.default.isExecutableFile(atPath: resolved.path)
    }
}
