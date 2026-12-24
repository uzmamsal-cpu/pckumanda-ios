import Foundation
import Security

/// Hangi bilgisayara, hangi anahtarla bağlanılacağı. Uygulamanın içinde ikisi de yoktur: bilgisayarın ekranındaki
/// kare kodla bir kez gelir, yalnız bu telefonun Anahtar Zinciri'nde durur (yedeğe ve başka telefona geçmez).
struct Bag: Codable, Equatable {
    let adres: URL, anahtar: String

    private static let kilit = NSLock()
    private static var bellek: Bag?
    private static let yer: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "bag", kSecAttrAccount: "bilgisayar"]

    static var simdiki: Bag? {
        kilit.lock()
        defer { kilit.unlock() }
        if bellek == nil { bellek = oku() ?? deneme }
        return bellek
    }

    private static func oku() -> Bag? {
        var c: CFTypeRef?
        guard SecItemCopyMatching(yer.merging([kSecReturnData: true]) { a, _ in a } as CFDictionary, &c) == errSecSuccess, let d = c as? Data else { return nil }
        return try? JSONDecoder().decode(Bag.self, from: d)
    }

    static func sakla(_ b: Bag) -> Bool {
        guard let d = try? JSONEncoder().encode(b) else { return false }
        kilit.lock()
        defer { kilit.unlock() }
        // ilk kilit açılışından sonra: Siri ve bildirim ekran kilitliyken de çalışır
        let ek: [CFString: Any] = [kSecValueData: d, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var sonuc = SecItemUpdate(yer as CFDictionary, ek as CFDictionary)  // yazılamazsa eski bağ kalsın diye önce silinmez
        if sonuc == errSecItemNotFound { sonuc = SecItemAdd(yer.merging(ek) { a, _ in a } as CFDictionary, nil) }
        guard sonuc == errSecSuccess else { return false }
        bellek = b
        return true
    }

    /// pckumanda://bagla?adres=…&kod=…  Yalnız Tailscale adresi: başka bir bağlantı uygulamayı yabancı bilgisayara çeviremez
    static func coz(_ u: URL) -> (adres: URL, kod: String)? {
        guard u.scheme == "pckumanda", u.host == "bagla", let p = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems,
              let a = p.first(where: { $0.name == "adres" })?.value, let kod = p.first(where: { $0.name == "kod" })?.value, !kod.isEmpty,
              let c = URLComponents(string: a), let ad = c.host?.lowercased(), let adres = c.url,
              c.user == nil, c.password == nil, c.path.isEmpty, c.query == nil, c.fragment == nil else { return nil }
        if c.scheme == "https", ad.hasSuffix(".ts.net") { return (adres, kod) }
        #if DEBUG
        if ad == "localhost" { return (adres, kod) }
        #endif
        return nil
    }

    static func bagla(_ adres: URL, _ kod: String) async throws {
        struct Cevap: Decodable { let anahtar: String }
        let veri = try await Baglanti.gonder(Baglanti.istek("esle", ["kod": kod], Bag(adres: adres, anahtar: "")))
        guard let c = try? JSONDecoder().decode(Cevap.self, from: veri), !c.anahtar.isEmpty else { throw Hata(mesaj: "Bilgisayardan anlaşılmayan cevap geldi") }
        guard sakla(Bag(adres: adres, anahtar: c.anahtar)) else { throw Hata(mesaj: "Telefona kaydedilemedi, yeniden deneyin") }
    }

    #if DEBUG
    /// Sanal iPhone denemeleri uydurma bilgisayara bağlı başlar
    private static var deneme: Bag? {
        ProcessInfo.processInfo.environment["BAGSIZ"] == nil ? Bag(adres: URL(string: "http://localhost:8898")!, anahtar: "deneme") : nil
    }
    #else
    private static let deneme: Bag? = nil
    #endif
}
