import Darwin
import Foundation

struct FavoriteScriptsStore {
    private let key = "favoriteScriptPaths"
    private let domain = (Bundle.main.bundleIdentifier ?? "com.local.MacTools") as CFString
    private let lockURL = URL.applicationSupportDirectory.appendingPathComponent("MacTools/favorites.lock")

    func scripts() throws -> [URL] {
        try synchronize()
        return paths().map { URL(fileURLWithPath: $0) }
    }

    @discardableResult
    func add(_ url: URL) throws -> Bool {
        let script = url.standardizedFileURL
        guard FavoriteScript.isRunnable(script) else {
            throw Failure(message: "Choose an existing executable file. To make a script executable, run chmod +x on the file, then try again.")
        }
        return try update { paths in
            guard !paths.contains(script.path) else { return }
            paths.append(script.path)
        }
    }

    func remove(_ script: URL) throws {
        _ = try update { $0.removeAll { $0 == script.path } }
    }

    private func paths() -> [String] {
        CFPreferencesCopyValue(key as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
            as? [String] ?? []
    }

    private func update(_ edit: (inout [String]) -> Void) throws -> Bool {
        // The menu and CLI can both edit the same preference. Lock the entire read-modify-write.
        try FileManager.default.createDirectory(at: lockURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = open(lockURL.path, O_CREAT | O_CLOEXEC | O_RDWR, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { throw lockError() }
        defer { close(descriptor) }
        while flock(descriptor, LOCK_EX) != 0 {
            if errno != EINTR { throw lockError() }
        }
        try synchronize()
        let existing = paths()
        var updated = existing
        edit(&updated)
        guard updated != existing else { return false }
        CFPreferencesSetValue(key as CFString, updated as CFArray, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        try synchronize()
        return true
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
}

enum FavoriteScript {
    static func isRunnable(_ script: URL) -> Bool {
        let resolved = script.resolvingSymlinksInPath()
        return (try? resolved.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
            && FileManager.default.isExecutableFile(atPath: resolved.path)
    }
}
