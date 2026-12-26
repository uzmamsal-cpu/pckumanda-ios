import Security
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

    /// Özel ağsız: karede ev ağı adresleri ve parmak izi; izsiz, dışarıdaki ya da karışık adres kabul edilmez
    func testAyniWifi() async throws {
        let iz = String(repeating: "A", count: 43)
        func coz(_ a: [String], _ p: String?) -> [String]? {
            var c = URLComponents(string: "pckumanda://bagla")!
            c.queryItems = a.map { URLQueryItem(name: "adres", value: $0) } + [URLQueryItem(name: "kod", value: "k")] + (p.map { [URLQueryItem(name: "parmak", value: $0)] } ?? [])
            return Davet(c.url!).flatMap { $0.tur == .bilgisayar && $0.parmak == p ? $0.adresler.map(\.absoluteString) : nil }
        }
        let iyi = ["https://ev-pc.local:8800", "https://192.168.1.5:8800", "https://100.101.102.103:8800"]
        XCTAssertEqual(coz(iyi, iz), iyi)
        XCTAssertEqual(coz(["https://10.0.0.4:8800"], iz), ["https://10.0.0.4:8800"])
        XCTAssertNil(coz(iyi, nil))
        XCTAssertNil(coz(iyi, "kisa"))
        for kotu in ["https://8.8.8.8:8800", "https://172.32.0.1:8800", "https://kotu.com:8800", "https://a.b.local:8800", "http://192.168.1.5:8800", "https://192.168.1.5:443", "https://pc.agim.ts.net:8798"] {
            XCTAssertNil(coz([iyi[0], kotu], iz), kotu)
        }
        XCTAssertNil(Davet(yazilan: "https://192.168.1.5:8800", kod: "k"))
        XCTAssertNil(Davet(yazilan: "100.101.102.103:8800", kod: "k"))

        let ilk = Bag.al(.bilgisayar)!
        defer {  // öteki denemeler buna bağlı; kasada kalırsa bağsız açılış denenemez
            _ = Bag.sakla(ilk, .bilgisayar)
            SecItemDelete([kSecClass: kSecClassGenericPassword, kSecAttrService: "bag", kSecAttrAccount: "bilgisayar"] as CFDictionary)
        }
        let parmak = String(decoding: try await URLSession.shared.data(from: URL(string: "http://localhost:8898/parmak")!).0, as: UTF8.self)
        let olu = URL(string: "https://localhost:8999")!, canli = URL(string: "https://localhost:8901")!
        let d = Davet(URL(string: "pckumanda://bagla?adres=https%3A%2F%2Flocalhost%3A8999&adres=https%3A%2F%2Flocalhost%3A8901&kod=dogru&parmak=" + parmak)!)!
        try await d.bagla()  // ilk adres cevap vermiyor: ikinciden bağlanır
        XCTAssertEqual(Bag.al(.bilgisayar), Bag(adres: canli, anahtar: "deneme", parmak: parmak, adresler: [olu, canli]))
        XCTAssertTrue(Bag.sakla(Bag(adres: olu, anahtar: "deneme", parmak: parmak, adresler: [olu, canli]), .bilgisayar))
        do { try await Baglanti.iste("guc"); XCTFail("ölü adres cevap verdi") } catch let h as Hata { XCTAssertTrue(h.kopuk) }
        for _ in 0..<50 where Bag.al(.bilgisayar)?.adres != canli { try await Task.sleep(nanoseconds: 100_000_000) }  // kendisi geçer
        XCTAssertEqual(Bag.al(.bilgisayar)?.adres, canli)
        try await Baglanti.iste("guc")
        XCTAssertTrue(Bag.sakla(Bag(adres: URL(string: "https://127.0.0.1:8901")!, anahtar: "deneme", parmak: iz), .bilgisayar))
        do { try await Baglanti.iste("guc", nil); XCTFail("yabancı sertifikayla konuştu") } catch let h as Hata { XCTAssertTrue(h.kopuk) }
    }

    func testProgramArama() {
        for a in ["ses degis", "DEĞİŞ", " ses", "", " ", "tırıcı"] { XCTAssertTrue(UygulamaListesi.uyar("Ses Değiştirici", a), a) }
        XCTAssertFalse(UygulamaListesi.uyar("Ses Değiştirici", "steam"))
        XCTAssertTrue(UygulamaListesi.uyar("AĞ IZLEME", "ağ ız"))
    }

    /// Bilgisayarın paketleri (libopus, 500 Hz) açılır; telefonunki de kendi çözücüsünden geçer
    func testKonusmaSesi() throws {
        func ton(_ b: [AVAudioPCMBuffer]) -> (tepe: Float, hz: Int) {
            let v = b.flatMap { Array(UnsafeBufferPointer(start: $0.floatChannelData![0], count: Int($0.frameLength))) }.suffix(4800)
            let gecis = zip(v, v.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
            return (v.map(abs).max() ?? 0, gecis * 48000 / max(v.count, 1))
        }
        let pc = SesYolu()
        let gelen = ton("eIMQrVaj4dgAAAZ3naPRd64cYO1bKIeyS/eO6oDFp6d1XuTiYT19GfSYSkOR08tf4SxkEeP1REC3bw3okXSo8/t+Iehhogb6m1EMOU7YXbr5QxLsEg/nkSkBgFMVSg== eKp+nz3av0zdoAehqMJQU0U6+ZHs9l8QPJI3qTP9otU85jpYJz19fhGrxMH67zmUAge1eY/JpVPvuBBim781/dexrRw= eJ/6ZuOYl5fzyQ5iXki5LjCc2P9sOKyWY4OajHC6q5lf6eQsnI6cLY1gi6ts83xsOl6EFPhshd1l8vlMv4RVbLS3 eJ/6ZuOYl71JXzQbgTAO9ilwRXf8b5MBlm9H2imfpUAsufbocSnLYwhsAABYji9C2e2yidCURo09cmTsWty4 eJ/6ZuOYl7zDJghQXGynK6VPVWBT4JYrLsIqYAMER4k7Zbe5bC9+9DzzJaDtJUKd7VhF1WxoHTNljIW5z116H1Tk9g== eJ/6ZuOYl7zOmDRkYrITWU2cbn8jN57IdtgGfZIek5sk+rANbFnicK/LxRDql8NiVHCY5lfrIc4etu1ywirFRjc= eJ/6ZuOYl71JkahqAJ3SO+WCBw78i/2om7sgCODF/AZetbBMufCRPSggxXO7/t5E0tgRluTdUhJGT9DgF8pq8zEprq8= eJ/6ZuOYl5fzQgvcDVPAHXA90WajzuNdPhR2qWsg52RpTZjh1IWtVvVx50TzbsyKzcmoI9C0h8OgdnEr1Fv5Nw== eJ/6ZuOYl7zOmCm0lXQKCzweXTZYjnEGbQ/YsbKZMjnF51vAi1WbMUR22ooTnQ+UrBR6mvIRXSvdgcxJa+ztwOjt SJ1ppuOYl7zOxXXQQTcCUhMU0Yh7y0gKNQSAorxsIJhxjkMucwjb8/EJEuWXwD0/3DrA".split(separator: " ").compactMap { pc.cozumle(Data(base64Encoded: String($0))!) })
        XCTAssertGreaterThan(gelen.tepe, 0.2)
        XCTAssertEqual(gelen.hz, 500, accuracy: 20)
        for hiz in [48000.0, 24000, 16000] {  // mikrofonun hızı kulaklığa göre değişir
            let s = SesYolu(), f = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: hiz, channels: 1, interleaved: false)!
            var paketler: [Data] = []
            for n in 0..<40 {
                let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: 512)!
                b.frameLength = 512
                for i in 0..<512 { b.floatChannelData![0][i] = 0.3 * sin(Float(n * 512 + i) * 2 * .pi * 500 / Float(hiz)) }
                paketler += s.kodla(b)
            }
            XCTAssertEqual(Double(paketler.count), 40 * 512 / hiz * 50, accuracy: 4, "\(hiz)")
            XCTAssertLessThan(paketler.map(\.count).max() ?? 9999, 400)
            let c = ton(paketler.compactMap { s.cozumle($0) })
            XCTAssertGreaterThan(c.tepe, 0.15, "\(hiz)")
            XCTAssertEqual(c.hz, 500, accuracy: 20, "\(hiz)")
        }
        XCTAssertNil(pc.cozumle(Data()))
        _ = pc.cozumle(Data([0xFF, 0xFF, 0xFF]))  // bozuk paket çökertmez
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
        s = []
        for m in ["a", "\u{8}", "b"] { Fare.ekle(&s, Fare.Olay(is_: "yaz", ekran: 0, x: nil, y: nil, metin: m)) }
        XCTAssertEqual(s.map { $0.metin }, ["a\u{8}b"])
        s = []
        for (n, birak) in [(1.0, false), (2, false), (3, true), (4, false)] { Fare.ekle(&s, Fare.Olay(is_: "yol", ekran: 0, noktalar: [[n, 0, 0]], birak: birak)) }
        XCTAssertEqual(s.map { $0.noktalar.map { $0[0] } }, [[1, 2, 3], [4]])  // parmak kalktıktan sonrası yeni harekettir
        XCTAssertEqual(s.map { $0.birak }, [true, false])
    }

    private func ornek(_ n: Int) -> Data { Data((0..<n).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ ($0 >> 8)) }) }

    @MainActor private func aktarimBitsin(satir: UInt = #line) async throws {
        for _ in 0..<240 where Aktarim.shared.satirlar.contains(where: { !$0.bitti }) { try await Task.sleep(nanoseconds: 500_000_000) }
        XCTAssertEqual(Aktarim.shared.satirlar.filter { !$0.bitti || $0.hatali }.map { $0.ad + ": " + $0.yazi }, [], line: satir)
    }

    /// iOS'un arka plan servisiyle iki cihazdan: alma, klasör, yarıda kopan gönderme. Android'inki kendi sertifikasıyla.
    @MainActor func testDosyaAktarimi() async throws {
        func sor(_ y: String) async throws -> Data { try await URLSession.shared.data(from: URL(string: "http://localhost:8898/" + y)!).0 }
        _ = try await sor("sifirla")
        let parmak = String(decoding: try await sor("parmak"), as: UTF8.self)
        XCTAssertTrue(Bag.sakla(Bag(adres: URL(string: "https://localhost:8900")!, anahtar: "deneme", parmak: parmak), .android))
        defer { Bag.kes(.android); Bag.kesildi(.android) }
        let belgeler = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        for t in Tur.allCases {
            let s = Sunucu.al(t)
            let ilk = try await s.liste("").varsayilan
            let kok = try XCTUnwrap(ilk)
            let ogeler = try await s.liste(kok).ogeler
            XCTAssertTrue(ogeler.allSatisfy { $0.cihaz == t })
            for a in ["rastgele.bin", "Klasör"] { try? FileManager.default.removeItem(at: belgeler.appendingPathComponent(a)) }
            try await Aktarim.shared.al(ogeler.filter { ["rastgele.bin", "Klasör"].contains($0.ad) }, fotograflara: false)
            try await aktarimBitsin()
            XCTAssertEqual(try Data(contentsOf: belgeler.appendingPathComponent("rastgele.bin")), ornek(1_500_123))
            XCTAssertEqual(try String(contentsOf: belgeler.appendingPathComponent("Klasör/alt/ş&+.txt")), "alt")
            let ad = "kopuk ğ&+ \(t.rawValue).bin", yol = FileManager.default.temporaryDirectory.appendingPathComponent(ad)
            try ornek(700_001).write(to: yol)
            await Aktarim.shared.dosyalardan([yol], cihaz: t, pcKlasor: kok)
            try await aktarimBitsin()
            let son = try await s.liste(kok).ogeler
            let bakilan = try await s.bakmaIcin(try XCTUnwrap(son.first { $0.ad == ad }))
            XCTAssertEqual(try Data(contentsOf: bakilan), ornek(700_001))
            Aktarim.shared.temizle()
        }
    }

    func testEskiKayitOkunur() throws {
        let g = try JSONDecoder().decode(Gorev.self, from: Data(#"{"kimlik":"a","tur":"al","ad":"b","kaynak":"c","klasor":""}"#.utf8))
        XCTAssertEqual(g.cihaz, .bilgisayar)
        var h = g
        h.cihaz = .android
        XCTAssertEqual(try JSONDecoder().decode(Gorev.self, from: JSONEncoder().encode(h)), h)
    }
}
