import Foundation

/// Cihazın ekranındaki kod: kare olarak okutulur ya da adresiyle elle yazılır
struct Davet: Equatable {
    let tur: Tur, adresler: [URL], kod: String
    var parmak: String? = nil
    var adres: URL { adresler[0] }
    private var yerel: Bool { tur == .bilgisayar && parmak != nil }  // özel ağsız, aynı Wi-Fi'dan

    /// pckumanda://bagla?adres=…&kod=…[&parmak=…]  Yalnız Tailscale ya da ev ağı adresi: başka bir bağlantı uygulamayı yabancı cihaza çeviremez.
    /// Bilgisayar özel ağsız da açıksa birden çok adres gelir (evdeki, dışarıdaki); hepsi aynı sertifikadır.
    init?(_ u: URL) {
        guard u.scheme == "pckumanda", u.host == "bagla", let p = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems,
              let kod = p.first(where: { $0.name == "kod" })?.value else { return nil }
        let parmak = p.first { $0.name == "parmak" }?.value
        let adresler = p.filter { $0.name == "adres" }.compactMap(\.value)
        guard (1...4).contains(adresler.count) else { return nil }
        self.init(adresler: adresler, kod: kod, parmak: parmak)
        if tur == .android, parmak == nil { return nil }  // karede parmak izi hep vardır
    }

    /// Elle yazılan: "bilgisayar.agim.ts.net" ya da "100.101.102.103"; kapı yazılmazsa kendisi eklenir
    init?(yazilan: String, kod: String) {
        var a = yazilan.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !a.contains("://") { a = "https://" + a }
        guard var c = URLComponents(string: a), let ad = c.host else { return nil }
        if c.port == nil { c.port = Self.tailscaleIP(ad) ? 8799 : 8798 }
        self.init(adresler: [c.string ?? ""], kod: kod.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), parmak: nil)
    }

    private init?(adresler: [String], kod: String, parmak: String?) {
        guard !kod.isEmpty, parmak == nil || parmak!.count == 43 else { return nil }
        var turler: Set<Tur> = [], url: [URL] = []
        for a in adresler {
            guard let c = URLComponents(string: a), let ad = c.host?.lowercased(), let u = c.url,
                  c.user == nil, c.password == nil, c.path.isEmpty, c.query == nil, c.fragment == nil,
                  let t = Self.turu(c, ad, parmak != nil) else { return nil }
            turler.insert(t)
            url.append(u)
        }
        guard turler.count == 1, let t = turler.first, url.count == 1 || t == .bilgisayar && parmak != nil && !url.contains(where: { $0.host?.hasSuffix(".ts.net") == true }) else { return nil }
        tur = t
        self.adresler = url
        self.kod = kod
        self.parmak = url[0].host?.lowercased().hasSuffix(".ts.net") == true ? nil : parmak
    }

    private static func turu(_ c: URLComponents, _ ad: String, _ izli: Bool) -> Tur? {
        #if DEBUG
        if ad == "localhost" { return [8898, 8901, 8999].contains(c.port ?? 0) ? .bilgisayar : .android }
        #endif
        guard c.scheme == "https" else { return nil }
        if ad.hasSuffix(".ts.net") { return .bilgisayar }
        if c.port == 8800 { return izli && (tailscaleIP(ad) || evdeki(ad)) ? .bilgisayar : nil }  // ev ağında sertifikayı ilk görende ezberlemek güvenli değil: iz karede gelmeli
        return tailscaleIP(ad) ? .android : nil
    }

    /// Ev ağı: 192.168…, 10…, 172.16–31… ya da "bilgisayar.local"
    private static func evdeki(_ s: String) -> Bool {
        if s.hasSuffix(".local") { return s.range(of: "^[a-z0-9-]{1,63}\\.local$", options: .regularExpression) != nil }
        let p = s.split(separator: ".", omittingEmptySubsequences: false).compactMap { UInt8($0) }
        return p.count == 4 && s.filter { $0 == "." }.count == 3 && (p[0] == 10 || p[0] == 192 && p[1] == 168 || p[0] == 172 && (16...31).contains(p[1]))
    }

    /// 100.64.0.0/10
    static func tailscaleIP(_ s: String) -> Bool {
        let p = s.split(separator: ".", omittingEmptySubsequences: false).compactMap { UInt8($0) }
        return p.count == 4 && s.filter { $0 == "." }.count == 3 && p[0] == 100 && (64...127).contains(p[1])
    }

    func bagla() async throws {
        let son = Date().addingTimeInterval(yerel ? 25 : 0)  // ilk seferde iOS "yerel ağ" iznini sorar, soru ekrandayken bağlanılamaz
        while true {
            for a in adresler {
                do { return try await bagla(a) } catch let h as Hata where h.kopuk {
                    if a == adresler.last, Date() >= son { throw yerel ? Hata(mesaj: "Bilgisayara ulaşılamıyor. Aynı Wi-Fi'da mısınız? Ayarlar'da PC Kumanda'nın Yerel Ağ izni açık mı?", kopuk: true) : h }
                }
            }
            try await Task.sleep(nanoseconds: 1_000_000_000)
        }
    }

    private func bagla(_ adres: URL) async throws {
        struct Cevap: Decodable { let anahtar: String }
        Kimlik.bekle(adres, parmak)
        let oturum = Baglanti.yeniOturum()  // sertifika yalnız yeni bağlantıda sorulur: açık kalmış eskisi kullanılmasın
        defer {
            Kimlik.bekle(nil, nil)
            oturum.finishTasksAndInvalidate()
        }
        var istek = try Baglanti.istek("esle", ["kod": kod, "tur": "iphone", "ad": "iPhone"], Bag(adres: adres, anahtar: ""))
        if yerel { istek.timeoutInterval = 6 }
        let veri = try await Baglanti.gonder(istek, tur, oturum)
        guard let c = try? JSONDecoder().decode(Cevap.self, from: veri), !c.anahtar.isEmpty else { throw Hata(mesaj: tur.ayrilma + " anlaşılmayan cevap geldi") }
        let iz = Kimlik.gorulen ?? parmak
        guard tur == .bilgisayar || iz != nil || adres.scheme == "http" else { throw Hata(mesaj: "Android'in kimliği alınamadı, yeniden deneyin") }
        guard Bag.sakla(Bag(adres: adres, anahtar: c.anahtar, parmak: iz, adresler: yerel ? adresler : nil), tur) else { throw Hata(mesaj: "Telefona kaydedilemedi, yeniden deneyin") }
        Bag.kesildi(tur)
    }
}

/// Aynı bilgisayara evde Wi-Fi'dan, dışarıda özel ağdan: şimdiki adres susunca hangisi cevap veriyorsa ona geçilir
enum Yer {
    private static let kilit = NSLock()
    private static var son: [Tur: Date] = [:]

    private static func sira(_ t: Tur) -> Bool {
        kilit.lock()
        defer { kilit.unlock() }
        guard Date().timeIntervalSince(son[t] ?? .distantPast) > 3 else { return false }
        son[t] = Date()
        return true
    }

    static func sec(_ t: Tur) async {
        guard let b = Bag.al(t), let l = b.adresler, l.count > 1, sira(t) else { return }
        let oturum = Baglanti.yeniOturum()
        defer { oturum.invalidateAndCancel() }
        let bulunan = await withTaskGroup(of: URL?.self) { g -> URL? in
            for a in l {
                g.addTask {
                    guard var i = try? Baglanti.istek("cihazlar", nil, Bag(adres: a, anahtar: b.anahtar)) else { return nil }
                    i.timeoutInterval = 5
                    guard let c = try? await oturum.data(for: i).1 as? HTTPURLResponse, c.statusCode < 500 else { return nil }
                    return a
                }
            }
            for await a in g where a != nil {
                g.cancelAll()
                return a
            }
            return nil
        }
        guard let bulunan, bulunan != b.adres, Bag.al(t) == b else { return }  // arada kesilmiş ya da yeniden bağlanmış olabilir
        _ = Bag.sakla(Bag(adres: bulunan, anahtar: b.anahtar, parmak: b.parmak, adresler: l), t)
    }
}

/// Android'in ve ev ağındaki bilgisayarın sertifikasını kimse onaylamaz, kendi yaptığıdır: kimliği, eşlerken ezberlenen parmak izidir. Ötekiler iPhone'un olağan denetiminden geçer.
enum Kimlik {
    private static let kilit = NSLock()
    private static var bekleyen: (adres: String, parmak: String?)?
    private static var sonGorulen: String?

    static var gorulen: String? {
        kilit.lock()
        defer { kilit.unlock() }
        return sonGorulen
    }

    static func bekle(_ adres: URL?, _ parmak: String?) {
        kilit.lock()
        defer { kilit.unlock() }
        bekleyen = adres.flatMap { a in a.host.map { ("\($0):\(a.port ?? 443)", parmak) } }
        sonGorulen = nil
    }

    static func b64(_ d: Data) -> String { d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }

    static func denetle(_ s: URLAuthenticationChallenge, _ cevap: (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let yer = "\(s.protectionSpace.host):\(s.protectionSpace.port)"
        guard s.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust, let guven = s.protectionSpace.serverTrust,
              let ilk = (SecTrustCopyCertificateChain(guven) as? [SecCertificate])?.first else { return cevap(.performDefaultHandling, nil) }
        let gelen = b64(Bag.ozet(SecCertificateCopyData(ilk) as Data))
        kilit.lock()
        defer { kilit.unlock() }
        if let b = bekleyen, b.adres == yer {
            guard !yer.contains(".ts.net:") else { return cevap(.performDefaultHandling, nil) }
            guard b.parmak == nil || b.parmak == gelen else { return cevap(.cancelAuthenticationChallenge, nil) }
            sonGorulen = gelen  // elle yazılan adreste ilk görülen ezberlenir: Tailscale'de o adres zaten yalnız o telefonundur
            return cevap(.useCredential, URLCredential(trust: guven))
        }
        for t in Tur.allCases {
            guard let b = Bag.al(t) ?? Bag.kesilecek(t), let p = b.parmak, (b.adresler ?? [b.adres]).contains(where: { "\($0.host ?? ""):\($0.port ?? 443)" == yer }) else { continue }
            return p == gelen ? cevap(.useCredential, URLCredential(trust: guven)) : cevap(.cancelAuthenticationChallenge, nil)
        }
        cevap(.performDefaultHandling, nil)
    }
}
