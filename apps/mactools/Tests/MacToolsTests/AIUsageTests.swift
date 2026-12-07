import Foundation
@testable import MacTools
import XCTest

final class AIUsageTests: XCTestCase {
    func testReadsAdditionalBucketsWithoutDuplicatingDefaultWindows() throws {
        let response = try JSONDecoder().decode(CodexRateLimits.self, from: Data("""
        {
          "rateLimits": {"limitId":"codex","planType":"pro","primary":{"usedPercent":32,"windowDurationMins":300,"resetsAt":1700000000}},
          "rateLimitsByLimitId": {
            "codex":{"primary":{"usedPercent":32,"windowDurationMins":300,"resetsAt":1700000000}},
            "review":{"limitName":"Code Review","secondary":{"usedPercent":65,"windowDurationMins":1440}}
          }
        }
        """.utf8))
        XCTAssertEqual(response.plan, "pro")
        XCTAssertEqual(response.buckets.map(\.id), ["codex", "review"])
        XCTAssertEqual(response.buckets[0].windows.first?.remainingPercent, 68)
        XCTAssertEqual(response.buckets[0].windows.first?.reset, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(response.buckets[1].windows.first?.minutes, 1440)
        XCTAssertNil(response.buckets[1].windows.first?.reset)
    }

    func testLegacyAndUnsupportedResponses() throws {
        let decoder = JSONDecoder()
        let legacy = try decoder.decode(CodexRateLimits.self, from: Data("""
        {"rateLimits":{"secondary":{"usedPercent":10}}}
        """.utf8))
        XCTAssertEqual(legacy.buckets.first?.windows.first?.remainingPercent, 90)
        let unsupported = try decoder.decode(CodexRateLimits.self, from: Data("""
        {"rateLimits":{"primary":null,"secondary":null,"credits":{"hasCredits":true}}}
        """.utf8))
        XCTAssertTrue(unsupported.buckets.isEmpty)
    }
}
