import Foundation

struct Hata: Error {
    let mesaj: String
    var kopuk = false
}

/// Anahtar yalnız bağlı bilgisayara gider: yönlendirme izlenmez
private final class Yonlenmez: NSObject, URLSessionTaskDelegate {
    func urlSession(_: URLSession, task _: URLSessionTask, willPerformHTTPRedirection _: HTTPURLResponse, newRequest _: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum Baglanti {
    static let dustu = Notification.Name("bagDustu")  // başka telefon bağlandı: kare kod yeniden okutulmalı
    static let oturum: URLSession = {
        let a = URLSessionConfiguration.ephemeral
        a.timeoutIntervalForRequest = 15
        return URLSession(configuration: a, delegate: Yonlenmez(), delegateQueue: nil)
    }()

    static func istek(_ uc: String, _ govde: [String: Any]? = nil, _ bag: Bag? = Bag.simdiki) throws -> URLRequest {
        guard let bag else { throw Hata(mesaj: "Telefon bilgisayara bağlı değil") }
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
    static func iste(_ uc: String, _ govde: [String: Any]? = nil) async throws -> Data {
        try await gonder(istek(uc, govde))
    }

    static func gonder(_ i: URLRequest) async throws -> Data {
        let koptu = Hata(mesaj: i.httpBody == nil ? "Bilgisayara ulaşılamıyor" : "Bağlantı koptu, işlem yapılmamış olabilir", kopuk: true)
        guard let (veri, cevap) = try? await oturum.data(for: i) else {
            if Task.isCancelled { throw CancellationError() }
            throw koptu
        }
        switch (cevap as? HTTPURLResponse)?.statusCode ?? 502 {
        case 200..<300: return veri
        case 502: throw koptu  // Tailscale var, bilgisayardaki program cevap vermiyor
        case 401:
            if i.value(forHTTPHeaderField: "X-Anahtar") == Bag.simdiki?.anahtar { NotificationCenter.default.post(name: dustu, object: nil) }  // eski anahtarla yoldaki istek sayılmaz
            throw Hata(mesaj: "Telefon bilgisayara bağlı değil")
        default: throw Hata(mesaj: String(decoding: veri, as: UTF8.self))
        }
    }

    static func al<T: Decodable>(_ uc: String, _ govde: [String: Any]? = nil) async throws -> T {
        let veri = try await iste(uc, govde)
        do { return try JSONDecoder().decode(T.self, from: veri) } catch { throw Hata(mesaj: "Bilgisayardan anlaşılmayan cevap geldi") }
    }
}

// MARK: bilgisayarın cevapları

struct Ekranlar: Decodable { let ekranlar: [[Double]] }
struct Sonuc: Decodable { let sonuc: String }

struct Uygulamalar: Decodable, Equatable {
    struct Acik: Decodable, Equatable, Identifiable {
        let pid: Int, ad: String, pencere: Int, baslik: String, adet: Int, donuk: Bool, gb: Double, haber: Bool?  // kapanınca bildirim; nil: seçilemez
        var id: Int { pencere }
    }
    let acik: [Acik], kapanan: [String], kisayollar: [String]
}

struct Sesler: Decodable, Equatable {
    struct Duzey: Decodable, Equatable { let seviye: Int, sessiz: Bool }
    struct Uygulama: Decodable, Equatable, Identifiable {
        let ad: String, seviye: Int, sessiz: Bool
        var id: String { ad }
    }
    struct Cikis: Decodable, Equatable, Identifiable { let id: String, ad: String, secili: Bool }
    let calan: String?, ana: Duzey, cikislar: [Cikis], uygulamalar: [Uygulama]
}

struct Pano: Decodable, Equatable { let sesler: [String: [String]]? }
struct Guc: Decodable, Equatable { let acilis: String, bilgisayar: String, kapanis: String? }
struct Kalan: Decodable { let kalan: Int }
