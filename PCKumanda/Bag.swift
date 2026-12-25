import CryptoKit
import Foundation
import Security

/// Telefonun bağlanabildiği cihazlar; her birinden bir tane
enum Tur: String, Codable, CaseIterable, Identifiable {
    case bilgisayar, android
    var id: String { rawValue }
    var ad: String { self == .android ? "Android" : "Bilgisayar" }
    var yonelme: String { self == .android ? "Android'e" : "Bilgisayara" }
    var ayrilma: String { self == .android ? "Android'den" : "Bilgisayardan" }
    var simge: String { self == .android ? "candybarphone" : "desktopcomputer" }
}

/// Bir cihaza hangi adresten, hangi anahtarla bağlanılacağı. Uygulamanın içinde ikisi de yoktur: cihazın ekranındaki
/// kodla bir kez gelir, yalnız bu telefonun Anahtar Zinciri'nde durur (yedeğe ve başka telefona geçmez).
/// Bildirim eki de bu dosyayı kullanır: Android'in şifreli bildirimini açmak için.
struct Bag: Codable, Equatable {
    let adres: URL, anahtar: String
    var parmak: String? = nil  // Android'in kendi sertifikasının özeti; başka sertifikaya konuşulmaz
    var adresler: [URL]? = nil  // aynı bilgisayarın bütün adresleri (ev ağı, özel ağ); adres şu an kullanılan

    private static let kilit = NSLock()
    private static var bellek: [String: Bag] = [:]
    private static let ekte = Bundle.main.bundlePath.hasSuffix(".appex")  // bildirim eki uygulamanın değiştirdiği anahtarı hep yeniden okur

    /// "bilgisayar", "android"; kesilmiş ama cihaza henüz söylenememiş bağ: "kes-android"
    private static func yer(_ ad: String) -> [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: "bag", kSecAttrAccount: ad] }

    static func al(_ t: Tur) -> Bag? { al(t.rawValue) ?? deneme(t) }
    static func kesilecek(_ t: Tur) -> Bag? { al("kes-" + t.rawValue) }

    private static func al(_ ad: String) -> Bag? {
        kilit.lock()
        defer { kilit.unlock() }
        if !ekte, let b = bellek[ad] { return b }
        var c: CFTypeRef?
        guard SecItemCopyMatching(yer(ad).merging([kSecReturnData: true]) { a, _ in a } as CFDictionary, &c) == errSecSuccess, let d = c as? Data else { return nil }
        bellek[ad] = try? JSONDecoder().decode(Bag.self, from: d)
        return bellek[ad]
    }

    static func sakla(_ b: Bag, _ t: Tur) -> Bool { sakla(b, t.rawValue) }

    private static func sakla(_ b: Bag, _ ad: String) -> Bool {
        guard let d = try? JSONEncoder().encode(b) else { return false }
        kilit.lock()
        defer { kilit.unlock() }
        // ilk kilit açılışından sonra: Siri ve bildirim ekran kilitliyken de çalışır
        let ek: [CFString: Any] = [kSecValueData: d, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var sonuc = SecItemUpdate(yer(ad) as CFDictionary, ek as CFDictionary)  // yazılamazsa eski bağ kalsın diye önce silinmez
        if sonuc == errSecItemNotFound { sonuc = SecItemAdd(yer(ad).merging(ek) { a, _ in a } as CFDictionary, nil) }
        guard sonuc == errSecSuccess else { return false }
        bellek[ad] = b
        return true
    }

    private static func sil(_ ad: String) {
        kilit.lock()
        defer { kilit.unlock() }
        SecItemDelete(yer(ad) as CFDictionary)
        bellek[ad] = nil
    }

    /// Telefondan hemen silinir; cihaza söylenene kadar ayrı yerde bekler
    static func kes(_ t: Tur) {
        if let b = al(t) { _ = sakla(b, "kes-" + t.rawValue) }
        sil(t.rawValue)
        #if DEBUG
        kesilenler.insert(t)
        #endif
    }

    static func kesildi(_ t: Tur) { sil("kes-" + t.rawValue) }

    static func ozet(_ d: Data) -> Data { Data(SHA256.hash(data: d)) }

    struct AndroidYazisi: Decodable {
        let baslik, yazi: String
        var no: Int?, cevap: Bool?, arama: Bool?
    }

    /// Android'in bildirimi: şifresi anahtarın özetinden çıkar, onu yalnız iki telefon bilir
    static func bildirimAc(_ sifreli: String, anahtar: String) -> AndroidYazisi? {
        let onalti = ozet(Data(anahtar.utf8)).map { String(format: "%02x", $0) }.joined()
        guard let d = Data(base64Encoded: sifreli), let kutu = try? AES.GCM.SealedBox(combined: d),
              let acik = try? AES.GCM.open(kutu, using: SymmetricKey(data: ozet(Data(("bildirim:" + onalti).utf8)))),
              let y = try? JSONDecoder().decode(AndroidYazisi.self, from: acik) else { return nil }
        return y
    }

    #if DEBUG
    private static var kesilenler: Set<Tur> = []
    /// Sanal iPhone denemeleri uydurma cihazlara bağlı başlar
    private static func deneme(_ t: Tur) -> Bag? {
        let ortam = ProcessInfo.processInfo.environment
        guard !kesilenler.contains(t), ortam["BAGSIZ"] == nil, t == .bilgisayar || ortam["ANDROID"] != nil else { return nil }
        return Bag(adres: URL(string: t == .android ? "http://localhost:8899" : "http://localhost:8898")!, anahtar: "deneme")
    }
    #else
    private static func deneme(_: Tur) -> Bag? { nil }
    #endif
}
