import Foundation

struct AIUsageAccounts {
    private static let key = "aiUsageAccounts"
    private let defaults: UserDefaults
    private let root: URL

    init(
        defaults: UserDefaults = .standard,
        root: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/MacTools/AIUsage", isDirectory: true)
    ) {
        self.defaults = defaults
        self.root = root
    }

    func load() -> [AIUsageAccount] {
        guard let data = defaults.data(forKey: Self.key) else { return [] }
        return (try? JSONDecoder().decode([AIUsageAccount].self, from: data)) ?? []
    }

    func save(_ accounts: [AIUsageAccount]) throws {
        defaults.set(try JSONEncoder().encode(accounts), forKey: Self.key)
    }

    func prepareHome(for id: UUID) throws -> URL {
        do {
            try prepareDirectory(root, intermediates: true)
            let home = directory(for: id)
            try prepareDirectory(home, intermediates: false)
            try validateCredentialFile(in: home)
            return home
        } catch {
            throw AIUsageFailure.storage
        }
    }

    func removeHome(for id: UUID) throws {
        do {
            let home = directory(for: id)
            // Don't traverse a redirected storage directory during deletion.
            guard FileManager.default.fileExists(atPath: root.path) else { return }
            try prepareDirectory(root, intermediates: false)
            do {
                try FileManager.default.removeItem(at: home)
            } catch let error as CocoaError where error.code == .fileNoSuchFile {
                return
            }
        } catch {
            throw AIUsageFailure.storage
        }
    }

    private func directory(for id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    private func validateCredentialFile(in home: URL) throws {
        let path = home.appendingPathComponent("auth.json").path
        let files = FileManager.default
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try files.attributesOfItem(atPath: path)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return
        }
        // Codex can write through auth.json links. Keep refresh and sign-in confined to this account.
        guard attributes[.type] as? FileAttributeType == .typeRegular,
              (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(),
              (attributes[.referenceCount] as? NSNumber)?.intValue == 1
        else { throw AIUsageFailure.storage }
        if (attributes[.posixPermissions] as? NSNumber)?.intValue != 0o600 {
            try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        }
    }

    private func prepareDirectory(_ directory: URL, intermediates: Bool) throws {
        let files = FileManager.default
        do {
            try files.createDirectory(
                at: directory,
                withIntermediateDirectories: intermediates,
                attributes: [.posixPermissions: 0o700]
            )
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            // Validate existing entries below, including symbolic links.
        }
        let attributes = try files.attributesOfItem(atPath: directory.path)
        guard attributes[.type] as? FileAttributeType == .typeDirectory,
              (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == getuid()
        else { throw AIUsageFailure.storage }
        if (attributes[.posixPermissions] as? NSNumber)?.intValue != 0o700 {
            try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        }
    }
}
