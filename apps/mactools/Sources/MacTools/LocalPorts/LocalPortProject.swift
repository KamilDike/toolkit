import Darwin
import Foundation

struct LocalPortProject: Hashable {
    let workingDirectory: String
    let label: String?

    static func read(_ pid: pid_t) -> Self? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafeBytes(of: &info.pvi_cdir.vip_path) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
        guard path.hasPrefix("/") else { return nil }
        return identify(in: URL(fileURLWithPath: path, isDirectory: true))
    }

    static func identify(in workingDirectory: URL) -> Self {
        let markers = ["package.json", "Package.swift", "pyproject.toml", "Cargo.toml", "go.mod", "Gemfile"]
        var directory = workingDirectory
        var nearestPackage: URL?
        while directory.path != "/" {
            let files = FileManager.default
            // Worktrees use a .git file. A checkout takes precedence over nested packages.
            if files.fileExists(atPath: directory.appendingPathComponent(".git").path) {
                return project(root: directory, workingDirectory: workingDirectory)
            }
            if nearestPackage == nil && markers.contains(where: {
                files.fileExists(atPath: directory.appendingPathComponent($0).path)
            }) {
                nearestPackage = directory
            }
            directory.deleteLastPathComponent()
        }
        if let nearestPackage {
            return project(root: nearestPackage, workingDirectory: workingDirectory)
        }
        return Self(workingDirectory: workingDirectory.path, label: nil)
    }

    private static func project(root: URL, workingDirectory: URL) -> Self {
        let subfolder = workingDirectory.pathComponents.dropFirst(root.pathComponents.count).joined(separator: "/")
        let name = root.lastPathComponent
        let label = subfolder.isEmpty ? name : "\(name) / \(subfolder)"
        return Self(workingDirectory: workingDirectory.path, label: label)
    }
}
