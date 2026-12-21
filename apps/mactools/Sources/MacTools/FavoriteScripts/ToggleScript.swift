import CryptoKit
import Darwin
import Foundation

struct ToggleScript {
    let script: URL

    // The Terminal job holds a kernel lock across MacTools relaunches. An empty
    // file left by a previous run can never identify a process to stop.
    private func withLockFile<T>(_ body: (Int32) throws -> T) throws -> T {
        let directory = URL.applicationSupportDirectory.appendingPathComponent("MacTools/Jobs")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let key = SHA256.hash(data: Data(script.path.utf8)).map { String(format: "%02x", $0) }.joined()
        let fd = open(directory.appendingPathComponent(key).path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw systemError() }
        defer { close(fd) }
        return try body(fd)
    }

    private func systemError() -> NSError {
        NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
    }

    private func owner() throws -> pid_t? {
        try withLockFile { fd in
            var lock = flock()
            lock.l_type = Int16(F_WRLCK)
            guard fcntl(fd, F_GETLK, &lock) == 0 else { throw systemError() }
            return lock.l_type == F_UNLCK ? nil : lock.l_pid
        }
    }

    var isRunning: Bool { (try? owner()) != nil }

    func stop() throws {
        guard let pid = try owner(), pid > 1, getpgid(pid) == pid else { return }
        guard kill(-pid, SIGTERM) == 0 || errno == ESRCH else { throw systemError() }
    }

    // Run as the foreground job in Terminal. Keep the child in that group so
    // interactive input, Ctrl-C and Stop all reach the script and its children.
    func supervise() throws -> Int32 {
        guard getpid() == getpgrp() else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM))
        }
        return try withLockFile { fd in
            var lock = flock()
            lock.l_type = Int16(F_WRLCK)
            guard fcntl(fd, F_SETLK, &lock) == 0 else { throw systemError() }
            var child: pid_t = 0
            let path = strdup(script.path)
            defer { free(path) }
            var argv = [path, nil]
            let result = posix_spawn(&child, script.path, nil, nil, &argv, environ)
            guard result == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(result)) }
            signal(SIGTERM, SIG_IGN)
            signal(SIGINT, SIG_IGN)
            var status: Int32 = 0
            while waitpid(child, &status, 0) < 0 {
                if errno != EINTR { throw systemError() }
            }
            return status & 127 == 0 ? status >> 8 : 128 + (status & 127)
        }
    }
}
