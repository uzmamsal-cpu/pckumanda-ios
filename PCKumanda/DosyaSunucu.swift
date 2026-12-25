import CryptoKit
import Foundation

/// Dosyalar sekmesinin cihazla konuşması: bilgisayar da Android de aynı uçları verir (/api/dosya/…).
struct Oge: Decodable, Identifiable, Hashable {
    let ad: String
    let yol: String
    let klasor: Bool
    let boyut: Int64?
    let tarih: Double?
    var cihaz = Tur.bilgisayar  // hangi cihazdan; cevapta yoktur
    var id: String { yol }
    enum CodingKeys: CodingKey { case ad, yol, klasor, boyut, tarih }
}

struct Liste: Decodable {
    let yol: String
    let ad: String
    var ogeler: [Oge]
    let varsayilan: String? // ilk ekrandan gönderilenlerin gittiği klasör
    var kesik: Bool? = nil // arama / son dosyalar süre dolduğu için yarıda kaldı
}

struct Agac: Decodable {
    let dosyalar: [AgacDosya]
    let atlanan: Int?
}

struct AgacDosya: Decodable {
    let yol: String
    let goreli: String
    let boyut: Int64
    let tarih: Double
}

enum SunucuHatasi: LocalizedError {
    case ulasilamadi(String), mesaj(String)
    var errorDescription: String? {
        switch self {
        case .ulasilamadi(let neden): return neden
        case .mesaj(let m): return m
        }
    }

    /// Hangisi kapalı: Tailscale'se kullanıcı yolda açar; bilgisayar ya da programsa boşuna denemez.
    static func baglantiYok(_ t: Tur, _ e: Error? = nil, kod: Int = 0) -> SunucuHatasi {
        if [502, 503, 504].contains(kod) { return .ulasilamadi("Bilgisayardaki PC Kumanda kapalı") } // Tailscale var, program yok
        switch (e as? URLError)?.code {
        case .cannotFindHost?, .dnsLookupFailed?: return .ulasilamadi("Bilgisayar bulunamadı. Aynı Wi-Fi ya da özel ağ (VPN) açık mı?") // bilgisayarın adı yalnız Tailscale'de çözülür
        case .notConnectedToInternet?: return .ulasilamadi("iPhone'da internet yok")
        default: return .ulasilamadi(t.yonelme + " ulaşılamıyor")
        }
    }
}

final class Sunucu {
    private static let hepsi = Dictionary(uniqueKeysWithValues: Tur.allCases.map { ($0, Sunucu($0)) })
    static func al(_ t: Tur) -> Sunucu { hepsi[t]! }
    private let tur: Tur
    private init(_ t: Tur) { tur = t }
    private let akis: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        c.timeoutIntervalForRequest = 60  // büyük dosyanın özeti çıkarılırken beklenir
        return URLSession(configuration: c, delegate: Yonlenmez(), delegateQueue: nil)
    }()

    /// Sorgu değerleri elle kodlanır: URLComponents "+", "&" ve "=" harflerini kodlamaz, dosya adı bozulur.
    static func kodla(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"))!
    }

    func istek(_ yol: String, _ sorgu: [(String, String)] = [], yontem: String = "GET") throws -> URLRequest {
        guard let bag = Bag.al(tur) else { throw SunucuHatasi.mesaj(tur.yonelme + " bağlı değilsiniz") }
        let s = sorgu.map { "\($0.0)=\(Self.kodla($0.1))" }.joined(separator: "&")
        var r = URLRequest(url: URL(string: bag.adres.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/api/dosya/" + yol + (s.isEmpty ? "" : "?" + s))!)
        r.httpMethod = yontem
        r.setValue("1", forHTTPHeaderField: "X-Aktar")
        r.setValue(bag.anahtar, forHTTPHeaderField: "X-Anahtar")
        return r
    }

    func veri(_ r: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let d: Data, y: URLResponse
        do { (d, y) = try await akis.data(for: r) } catch { throw SunucuHatasi.baglantiYok(tur, error) }
        guard let h = y as? HTTPURLResponse else { throw SunucuHatasi.baglantiYok(tur) }
        if h.statusCode == 401 {
            Self.dustu(r, tur)
            throw SunucuHatasi.mesaj(tur.yonelme + " bağlı değilsiniz")
        }
        if [502, 503, 504].contains(h.statusCode) { throw SunucuHatasi.baglantiYok(tur, kod: h.statusCode) } // program kapalı ya da yeniden açılıyor
        guard (200..<300).contains(h.statusCode) else {
            throw SunucuHatasi.mesaj(String(data: d, encoding: .utf8).flatMap { $0.isEmpty ? nil : $0 } ?? "Hata \(h.statusCode)")
        }
        return (d, h)
    }

    /// Cihaz bu iPhone'u artık tanımıyor; eski anahtarla yolda kalmış istek sayılmaz
    static func dustu(_ r: URLRequest?, _ t: Tur) {
        if let a = r?.value(forHTTPHeaderField: "X-Anahtar"), a == Bag.al(t)?.anahtar { NotificationCenter.default.post(name: Baglanti.dustu, object: t) }
    }

    private func liste(_ r: URLRequest) async throws -> Liste {
        var l = try JSONDecoder().decode(Liste.self, from: try await veri(r).0)
        for i in l.ogeler.indices { l.ogeler[i].cihaz = tur }
        return l
    }

    func liste(_ yol: String) async throws -> Liste {
        try await liste(istek("liste", [("yol", yol)]))
    }

    /// Masaüstü, Belgeler, İndirilenler'de son 7 günde değişen dosyalar (yeniden eskiye).
    func son() async throws -> Liste {
        try await liste(istek("son"))
    }

    /// Adla arama: klasörde ve alt klasörlerinde (ilk ekranda Masaüstü, Belgeler, İndirilenler, Resimler).
    func ara(_ sorgu: String, yol: String) async throws -> Liste {
        try await liste(istek("ara", [("q", sorgu), ("yol", yol)]))
    }

    /// Bilgisayarda sağ tık → Gönder → Telefon ile gönderilenler.
    func bekleyen() async throws -> [Oge] {
        struct Y: Decodable { let ogeler: [Oge] }
        return try JSONDecoder().decode(Y.self, from: try await veri(istek("bekleyen")).0).ogeler
    }

    /// Telefon sıraya aldı: bilgisayardaki bekleyenler listesinden düşer.
    func bekleyenSil(_ yol: String) async throws {
        _ = try await veri(istek("bekleyen", [("yol", yol)], yontem: "DELETE"))
    }

    static let bakmaSiniri: Int64 = 100 << 20 // bundan büyük belge önizlemeyle açılmaz (bellek), telefona alınır

    /// Kaydetmeden bakmak için (PDF, Word…): geçici klasöre kendi adıyla iner, birebir doğrulanır.
    /// Bir önceki bakılan silinir: telefonda yer tutmaz.
    func bakmaIcin(_ o: Oge) async throws -> URL {
        let (d, h) = try await veri(istek("indir", [("yol", o.yol)]))
        if let beklenen = h.value(forHTTPHeaderField: "X-SHA256")?.lowercased(), Ozet.hex(SHA256.hash(data: d)) != beklenen {
            throw SunucuHatasi.mesaj("Dosya bozuk geldi, yeniden deneyin")
        }
        let klasor = FileManager.default.temporaryDirectory.appendingPathComponent("Bakilan")
        try? FileManager.default.removeItem(at: klasor)
        try FileManager.default.createDirectory(at: klasor, withIntermediateDirectories: true)
        let url = klasor.appendingPathComponent(o.ad)
        try d.write(to: url)
        return url
    }

    /// Bilgisayarın (Gezgin'in) küçük resmi, JPEG. Önizlemesi olmayan dosyada hata.
    func onizleme(_ yol: String, boyut: Int) async throws -> Data {
        try await veri(istek("onizleme", [("yol", yol), ("boyut", String(boyut))])).0
    }

    /// Vazgeçilen gönderimin bilgisayarda bekleyen yarım dosyası silinir. Ulaşamazsa bilgisayar 7 gün sonra kendisi siler.
    func parcaSil(klasor: String, parca: String) {
        if let r = try? istek("yukle", [("klasor", klasor), ("parca", parca)], yontem: "DELETE") { akis.dataTask(with: r).resume() }
    }

    /// Klasördeki bütün dosyalar; `atlanan`: okunamayan (izin yok, yol çok uzun) öğe sayısı.
    func agac(_ yol: String) async throws -> Agac {
        try JSONDecoder().decode(Agac.self, from: try await veri(istek("agac", [("yol", yol)])).0)
    }
}
