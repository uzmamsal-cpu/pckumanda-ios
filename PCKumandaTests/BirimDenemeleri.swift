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
            return Davet(c.url!)?.adres.absoluteString
        }
        XCTAssertEqual(coz("https://pc.agim.ts.net:8798"), "https://pc.agim.ts.net:8798")
        for kotu in ["http://pc.agim.ts.net:8798", "https://kotu.com", "https://pc.ts.net.kotu.com", "https://kotuts.net", "https://pc.ts.net@kotu.com",
                     "https://a:b@pc.ts.net", "https://kotu.com/?x=.ts.net", "https://pc.ts.net/yol", "file:///x", ""] {
            XCTAssertNil(coz(kotu), kotu)
        }
        XCTAssertNil(coz("https://pc.agim.ts.net:8798", ""))
        XCTAssertNil(Davet(URL(string: "pckumanda://baska?adres=https%3A%2F%2Fpc.agim.ts.net&kod=k")!))
        XCTAssertNil(coz("https://100.101.102.103:8799"), "karedeki Android adresinde parmak izi şart")
    }

    func testElleYazilanAdres() {
        func yaz(_ a: String) -> String? { Davet(yazilan: a, kod: " abc ").map { "\($0.tur.rawValue) \($0.adres.absoluteString) \($0.kod)" } }
        XCTAssertEqual(yaz(" PC.agim.ts.net "), "bilgisayar https://pc.agim.ts.net:8798 ABC")
        XCTAssertEqual(yaz("pc.agim.ts.net:8798"), "bilgisayar https://pc.agim.ts.net:8798 ABC")
        XCTAssertEqual(yaz("100.101.102.103"), "android https://100.101.102.103:8799 ABC")
        for kotu in ["192.168.1.5", "100.63.1.1", "100.128.1.1", "100.64.1", "100.64.1.1.1", "kotu.com", "http://100.64.1.1", "8.8.8.8", ""] { XCTAssertNil(yaz(kotu), kotu) }
    }

    /// Android'in sertifikası ezberdekiyle aynı değilse hiçbir şey gönderilmez
    func testSertifikaEzberi() async throws {
        defer { Bag.kes(.android); Bag.kesildi(.android) }
        let parmak = String(decoding: try await URLSession.shared.data(from: URL(string: "http://localhost:8898/parmak")!).0, as: UTF8.self)
        func kare(_ p: String) -> Davet { Davet(URL(string: "pckumanda://bagla?adres=https%3A%2F%2Flocalhost%3A8900&kod=dogru&parmak=" + p)!)! }
        do { try await kare(String(repeating: "A", count: 43)).bagla(); XCTFail("yabancı sertifikaya bağlandı") } catch let h as Hata { XCTAssertTrue(h.kopuk) }
        XCTAssertNil(Bag.al(.android))
        for d in [kare(parmak), Davet(yazilan: "https://localhost:8900", kod: "dogru")!] {
            try await d.bagla()
            XCTAssertEqual(Bag.al(.android)?.parmak, parmak)
            let _: AndroidDurum = try await Baglanti.al("durum", nil, .android)
        }
        XCTAssertTrue(Bag.sakla(Bag(adres: URL(string: "https://127.0.0.1:8900")!, anahtar: "deneme", parmak: String(repeating: "B", count: 43)), .android))
        do { try await Baglanti.iste("durum", nil, .android); XCTFail("sertifika değişince de konuştu") } catch let h as Hata { XCTAssertTrue(h.kopuk) }
    }

    func testSifreliBildirim() {
        let s = "AAECAwQFBgcICQoLNgshjFJOZxQcYaytp01LefPWp7WkPvUNy3HDV5efUIyXV5c516D3B/gWIG/MN2XyWmIrrz8RtmVjxHHkLPGflnHFmmhV2qMsFaLRn5hAhBM51NTaIjjB"
        XCTAssertEqual(Bag.bildirimAc(s, anahtar: "deneme")?.baslik, "WhatsApp · Ayşe")
        XCTAssertEqual(Bag.bildirimAc(s, anahtar: "deneme")?.yazi, "Yarın geliyor musunuz? 😀")
        XCTAssertNil(Bag.bildirimAc(s, anahtar: "baska"))
        XCTAssertNil(Bag.bildirimAc("bozuk", anahtar: "deneme"))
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

}
