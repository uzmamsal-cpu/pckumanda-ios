import XCTest
@testable import PCKumanda

final class SiriDenemesi: XCTestCase {
    func son() async throws -> String {
        String(decoding: try await URLSession.shared.data(from: URL(string: "http://localhost:8898/son")!).0, as: UTF8.self)
    }

    func testKomutlarDogruIstegiGonderir() async throws {
        _ = try await Kilitle().perform()
        var s = try await son()
        XCTAssertEqual(s, #"/api/guc 1 {"is":"kilitle"}"#)
        _ = try await Karart().perform()
        s = try await son()
        XCTAssertEqual(s, #"/api/guc 1 {"is":"karart"}"#)
        _ = try await Muzik().perform()
        s = try await son()
        XCTAssertEqual(s, #"/api/tus 1 {"tus":"oynat"}"#)
    }

    func testRetCevabiBasariSayilmaz() async throws {
        do { try await gonder("yok", [:]); XCTFail("hata bekleniyordu") } catch is Ulasilamadi {}
    }
}
