import Darwin
import Foundation

struct LocalPort: Hashable, Identifiable {
    enum Transport: String {
        case tcp = "TCP"
        case udp = "UDP"
    }

    struct Endpoint: Hashable {
        let transport: Transport
        let address: String
        let port: UInt16
        let pid: pid_t
    }

    let id: Endpoint
    let processName: String
    let identity: PortProcessIdentity?
    var project: LocalPortProject?
}

struct PortProcessIdentity: Equatable, Hashable {
    let owner: uid_t
    let startSeconds: UInt64
    let startMicroseconds: UInt64

    static func read(_ pid: pid_t) -> Self? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return Self(
            owner: info.pbi_uid,
            startSeconds: info.pbi_start_tvsec,
            startMicroseconds: info.pbi_start_tvusec
        )
    }
}

enum LocalPortScanner {
    static func scan() throws -> [LocalPort] {
        let tcp = try read(["-a", "-iTCP", "-sTCP:LISTEN"])
        let udp = try read(["-iUDP"])
        let ports = parse(tcp, transport: .tcp) + parse(udp, transport: .udp)
        let processIDs = Set(ports.compactMap { port in
            port.identity == nil ? nil : port.id.pid
        })
        let projects = Dictionary(uniqueKeysWithValues: processIDs.compactMap { pid in
            LocalPortProject.read(pid).map { (pid, $0) }
        })
        return ports.map { port in
            var port = port
            if port.identity != nil { port.project = projects[port.id.pid] }
            return port
        }
            .sorted {
                let first = $0.id
                let second = $1.id
                return (first.port, first.transport.rawValue, first.pid, first.address)
                    < (second.port, second.transport.rawValue, second.pid, second.address)
            }
    }

    static func parse(
        _ output: String,
        transport: LocalPort.Transport,
        identity: (pid_t) -> PortProcessIdentity? = PortProcessIdentity.read
    ) -> [LocalPort] {
        var processID: pid_t?
        var processName = ""
        var processIdentity: PortProcessIdentity?
        var endpoints: Set<LocalPort.Endpoint> = []
        var ports: [LocalPort] = []

        for field in output.split(separator: "\n") {
            let value = field.dropFirst()
            switch field.first {
            case "p":
                processID = pid_t(value)
                processName = ""
                processIdentity = processID.flatMap(identity)
            case "c":
                processName = String(value)
            case "n":
                guard let pid = processID, !value.contains("->"),
                      let separator = value.lastIndex(of: ":"),
                      let port = UInt16(value[value.index(after: separator)...]), port > 0 else { continue }
                let endpoint = LocalPort.Endpoint(
                    transport: transport, address: String(value[..<separator]), port: port, pid: pid
                )
                if endpoints.insert(endpoint).inserted {
                    ports.append(LocalPort(id: endpoint, processName: processName, identity: processIdentity))
                }
            default:
                break
            }
        }
        return ports
    }

    static func canStop(_ port: LocalPort) -> Bool {
        port.id.pid > 1 && port.id.pid != getpid() && port.identity?.owner == geteuid()
    }

    static func stop(_ port: LocalPort) throws {
        guard canStop(port), let expected = port.identity,
              PortProcessIdentity.read(port.id.pid) == expected else {
            throw Failure(message: "The process exited, changed, or is no longer available. Refresh Local Ports and try again.")
        }
        guard kill(port.id.pid, SIGTERM) == 0 else {
            let reason = String(cString: strerror(errno))
            throw Failure(message: "Refresh Local Ports and try again if the process is still listed. \(reason)")
        }
    }

    private static func read(_ arguments: [String]) throws -> String {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        task.arguments = ["-nP", "-Fpcn"] + arguments
        let output = Pipe()
        task.standardOutput = output
        task.standardError = output
        try task.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()

        // lsof returns 1 with no output when there are no matching sockets.
        if task.terminationReason == .exit && (task.terminationStatus == 0 ||
            (task.terminationStatus == 1 && data.isEmpty)) {
            return String(decoding: data, as: UTF8.self)
        }
        throw Failure(message: "macOS couldn’t list local sockets. Try refreshing Local Ports.")
    }

    private struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }
}
