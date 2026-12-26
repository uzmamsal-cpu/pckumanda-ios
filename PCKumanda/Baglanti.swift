import Foundation

struct Hata: Error {
    let mesaj: String
    var kopuk = false, dustu = false
}

/// Anahtar yalnız bağlı cihaza gider: yönlendirme izlenmez, Android'in sertifikası ezberdekiyle karşılaştırılır
final class Yonlenmez: NSObject, URLSessionTaskDelegate {
    func urlSession(_: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse, newRequest _: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func urlSession(_: URLSession, task _: URLSessionTask, didReceive soru: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        Kimlik.denetle(soru, completionHandler)
    }
}

enum Baglanti {
    static let dustu = Notification.Name("bagDustu")  // cihaz bu telefonu artık tanımıyor: kod yeniden okutulmalı. object: Tur
    static let oturum = yeniOturum()
    static func yeniOturum() -> URLSession {
        let a = URLSessionConfiguration.ephemeral
        a.timeoutIntervalForRequest = 15
        return URLSession(configuration: a, delegate: Yonlenmez(), delegateQueue: nil)
    }

    static func istek(_ uc: String, _ govde: [String: Any]? = nil, _ bag: Bag? = Bag.al(.bilgisayar)) throws -> URLRequest {
        guard let bag else { throw Hata(mesaj: "Bu cihaza bağlı değilsiniz") }
        var i = URLRequest(url: bag.adres.appendingPathComponent("api/" + uc))
        i.setValue("1", forHTTPHeaderField: "X-Aktar")
        i.setValue(bag.anahtar, forHTTPHeaderField: "X-Anahtar")
        if let govde {
            i.httpMethod = "POST"
            i.httpBody = try JSONSerialization.data(withJSONObject: govde, options: .sortedKeys)
        }
        return i
    }

    @discardableResult
    static func iste(_ uc: String, _ govde: [String: Any]? = nil, _ tur: Tur = .bilgisayar) async throws -> Data {
        try await gonder(istek(uc, govde, Bag.al(tur)), tur)
    }

    static func gonder(_ i: URLRequest, _ tur: Tur = .bilgisayar, _ oturum: URLSession = Baglanti.oturum) async throws -> Data {
        let koptu = Hata(mesaj: i.httpBody == nil ? tur.yonelme + " ulaşılamıyor" : "Bağlantı koptu, işlem yapılmamış olabilir", kopuk: true)
        guard let (veri, cevap) = try? await oturum.data(for: i) else {
            if Task.isCancelled { throw CancellationError() }
            if oturum === Baglanti.oturum { Task { await Yer.sec(tur) } }
            throw koptu
        }
        switch (cevap as? HTTPURLResponse)?.statusCode ?? 502 {
        case 200..<300: return veri
        case 502: throw koptu  // Tailscale var, bilgisayardaki program cevap vermiyor
        case 401:
            if i.value(forHTTPHeaderField: "X-Anahtar") == Bag.al(tur)?.anahtar { NotificationCenter.default.post(name: dustu, object: tur) }  // eski anahtarla yoldaki istek sayılmaz
            throw Hata(mesaj: tur.yonelme + " bağlı değilsiniz", dustu: true)
        default: throw Hata(mesaj: String(decoding: veri, as: UTF8.self))
        }
    }

    static func al<T: Decodable>(_ uc: String, _ govde: [String: Any]? = nil, _ tur: Tur = .bilgisayar) async throws -> T {
        let veri = try await iste(uc, govde, tur)
        do { return try JSONDecoder().decode(T.self, from: veri) } catch { throw Hata(mesaj: tur.ayrilma + " anlaşılmayan cevap geldi") }
    }
}

// MARK: cihazların cevapları

struct Cihazlar: Decodable, Equatable {
    struct Cihaz: Decodable, Equatable { let tur, ad: String }
    let cihazlar: [Cihaz]
}

struct AndroidDurum: Decodable, Equatable { let ad: String, en: Double, boy: Double, kilitli, ekran, dokunma, bildirim: Bool, arayan: String?, caliyor, yol, akici: Bool? }

struct AndroidHaberleri: Decodable, Equatable {
    struct Haber: Decodable, Equatable, Identifiable {
        let no: Int, uygulama, baslik, yazi, saat: String, cevap: Bool?
        var id: Int { no }
    }
    let haberler: [Haber]
}

struct Ekranlar: Decodable { let ekranlar: [[Double]] }
struct Sonuc: Decodable { let sonuc: String }

struct Uygulamalar: Decodable, Equatable {
    struct Acik: Decodable, Equatable, Identifiable {
        let pid: Int, ad: String, pencere: Int, baslik: String, adet: Int, donuk: Bool, gb: Double, islemci: Int, gpu: Int, haber: Bool?  // kapanınca bildirim; nil: seçilemez
        var id: Int { pencere }
    }
    struct Yuk: Decodable, Equatable { let bellek: Int, islemci: Int, gpu: Int }
    let acik: [Acik], kapanan: [String], kisayollar: [String], toplam: Yuk
}

struct Sesler: Decodable, Equatable {
    struct Duzey: Decodable, Equatable { let seviye: Int, sessiz: Bool }
    struct Uygulama: Decodable, Equatable, Identifiable {
        let ad: String, seviye: Int, sessiz: Bool, duy: Bool?  // nil: seçilemez
        var id: String { ad }
    }
    struct Cikis: Decodable, Equatable, Identifiable { let id: String, ad: String, secili: Bool }
    let calan: String?, ana: Duzey, cikislar: [Cikis], uygulamalar: [Uygulama], duyKapali: [String]?
    var secimVar: Bool { !(duyKapali ?? []).isEmpty || uygulamalar.contains { $0.duy == true } }
}

struct Pano: Decodable, Equatable { let sesler: [String: [String]]? }
struct Guc: Decodable, Equatable { let acilis: String, bilgisayar: String, kapanis: String? }
struct Gecmis: Decodable, Equatable {
    struct Haber: Decodable, Equatable, Identifiable {
        let no: Int, baslik, yazi, saat: String
        var id: Int { no }
    }
    let haberler: [Haber]
}

struct Kalan: Decodable { let kalan: Int }
struct Programlar: Decodable { let programlar: [String] }
