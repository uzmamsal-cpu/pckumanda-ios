import AVFoundation
import XCTest
@testable import PCKumanda

final class BirimDenemeleri: XCTestCase {
    func testVideoBirimleri() {
        // 4 ve 3 baytlık başlangıç kodları karışık; birimin içinde 0 0 3 geçebilir
        let d: [UInt8] = [0, 0, 0, 1, 0x67, 9, 0, 0, 3, 1, 0, 0, 0, 1, 0x68, 7, 0, 0, 1, 0x65, 5, 0, 2]
        XCTAssertEqual(Akis.birimler(d).map { Array(d[$0]) }, [[0x67, 9, 0, 0, 3, 1], [0x68, 7], [0x65, 5, 0, 2]])
        XCTAssertEqual(Akis.birimler([]).count, 0)
        XCTAssertEqual(Akis.birimler([0, 0, 1]).count, 0)
    }

    func testParcaParcaGelenKareler() {
        let akis: [UInt8] = [0, 0, 0, 3, 0, 0, 0, 1, 10, 11, 12, 0, 0, 0, 1, 0, 0, 1, 0, 20]
        for boy in 1...akis.count {  // ağ akışı nereden bölerse bölsün
            var kalan = Data(), cikan: [(no: UInt32, veri: [UInt8])] = []
            for i in stride(from: 0, to: akis.count, by: boy) {
                kalan.append(contentsOf: akis[i..<min(i + boy, akis.count)])
                cikan += Akis.kareler(&kalan)
            }
            XCTAssertEqual(cikan.map { $0.no }, [1, 256])
            XCTAssertEqual(cikan.map { $0.veri }, [[10, 11, 12], [20]])
            XCTAssertTrue(kalan.isEmpty)
        }
    }

    func testAcikProgramTanima() {
        XCTAssertTrue(Duzenler.acikMi("Opera GX tarayıcı", ["opera gx internet browser"]))
        XCTAssertTrue(Duzenler.acikMi("Steam", ["steam"]))
        XCTAssertFalse(Duzenler.acikMi("TeamSpeak", ["steam", "google chrome"]))
    }

    func testYalnizTailscaleAdresineBaglanir() {
        func coz(_ a: String, _ kod: String = "k") -> String? {
            var c = URLComponents(string: "pckumanda://bagla")!
            c.queryItems = [URLQueryItem(name: "adres", value: a), URLQueryItem(name: "kod", value: kod)]
            return Bag.coz(c.url!)?.adres.absoluteString
        }
        XCTAssertEqual(coz("https://pc.agim.ts.net:8798"), "https://pc.agim.ts.net:8798")
        for kotu in ["http://pc.agim.ts.net:8798", "https://kotu.com", "https://pc.ts.net.kotu.com", "https://kotuts.net", "https://pc.ts.net@kotu.com",
                     "https://a:b@pc.ts.net", "https://kotu.com/?x=.ts.net", "https://pc.ts.net/yol", "file:///x", ""] {
            XCTAssertNil(coz(kotu), kotu)
        }
        XCTAssertNil(coz("https://pc.agim.ts.net:8798", ""))
        XCTAssertNil(Bag.coz(URL(string: "pckumanda://baska?adres=https%3A%2F%2Fpc.agim.ts.net&kod=k")!))
    }

    func testBirikenFareHareketleriBirlesir() {
        var s: [Fare.Olay] = []
        for (i, x, ekran) in [("kay", 0.1, 0), ("kay", 0.2, 0), ("tikla", 0, 0), ("tikla", 0, 0), ("git", 0.3, 0), ("git", 0.4, 0), ("teker", 0, 0), ("teker", 0, 1)] {
            Fare.ekle(&s, Fare.Olay(is_: i, ekran: ekran, x: x, y: 1))
        }
        XCTAssertEqual(s.map { $0.is_ }, ["kay", "tikla", "tikla", "git", "teker", "teker"])
        XCTAssertEqual(s[0].x!, 0.3, accuracy: 1e-9)
        XCTAssertEqual(s[0].y, 2)
        XCTAssertEqual(s[3].x, 0.4)
    }

    @MainActor func testSessizSesCalinabilir() throws {
        XCTAssertEqual(try AVAudioPlayer(data: Haberci.sessizlik).duration, 1, accuracy: 0.01)
    }
}
