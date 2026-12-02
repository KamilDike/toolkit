import XCTest
@testable import MacTools

final class LocalPortScannerTests: XCTestCase {
    func testKeepsDistinctAddressesAndProcessesOnTheSamePort() {
        let output = """
            p250
            cDev Server
            f4
            n127.0.0.1:8080
            f5
            n127.0.0.1:8080
            f6
            n[::1]:8080
            p251
            cOther Server
            f4
            n127.0.0.1:8080
            """
        let ports = LocalPortScanner.parse(output, transport: .tcp, identity: { _ in nil })

        XCTAssertEqual(ports.map(\.id.port), [8080, 8080, 8080])
        XCTAssertEqual(ports.map(\.id.address), ["127.0.0.1", "[::1]", "127.0.0.1"])
        XCTAssertEqual(ports.map(\.id.pid), [250, 250, 251])
        XCTAssertEqual(ports.map(\.processName), ["Dev Server", "Dev Server", "Other Server"])
    }

    func testListsBoundUDPWithoutConnectedOrUnboundSockets() {
        let output = """
            p250
            cUDP Server
            f4
            n*:*
            f5
            n127.0.0.1:53500->127.0.0.1:53
            f6
            n*:53501
            """
        let ports = LocalPortScanner.parse(output, transport: .udp, identity: { _ in nil })

        XCTAssertEqual(ports.map(\.id.port), [53501])
        XCTAssertEqual(ports.map(\.id.transport), [.udp])
        XCTAssertFalse(ports.contains(where: LocalPortScanner.canStop))
    }
}
