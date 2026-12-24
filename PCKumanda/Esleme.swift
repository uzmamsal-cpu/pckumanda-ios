import Foundation

/// Cihazın ekranındaki kod: kare olarak okutulur ya da adresiyle elle yazılır
struct Davet: Equatable {
    let tur: Tur, adres: URL, kod: String
    var parmak: String? = nil

    /// pckumanda://bagla?adres=…&kod=…[&parmak=…]  Yalnız Tailscale adresi: başka bir bağlantı uygulamayı yabancı cihaza çeviremez
    init?(_ u: URL) {
        guard u.scheme == "pckumanda", u.host == "bagla", let p = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems,
              let a = p.first(where: { $0.name == "adres" })?.value, let kod = p.first(where: { $0.name == "kod" })?.value else { return nil }
        let parmak = p.first { $0.name == "parmak" }?.value
        self.init(adres: a, kod: kod, parmak: parmak)
        if tur == .android, parmak == nil { return nil }  // karede parmak izi hep vardır
    }

    /// Elle yazılan: "bilgisayar.agim.ts.net" ya da "100.101.102.103"; kapı yazılmazsa kendisi eklenir
    init?(yazilan: String, kod: String) {
        var a = yazilan.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !a.contains("://") { a = "https://" + a }
        guard var c = URLComponents(string: a), let ad = c.host else { return nil }
        if c.port == nil { c.port = Self.tailscaleIP(ad) ? 8799 : 8798 }
        self.init(adres: c.string ?? "", kod: kod.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), parmak: nil)
    }

    private init?(adres: String, kod: String, parmak: String?) {
        guard !kod.isEmpty, let c = URLComponents(string: adres), let ad = c.host?.lowercased(), let u = c.url,
              c.user == nil, c.password == nil, c.path.isEmpty, c.query == nil, c.fragment == nil else { return nil }
        let guvenli = c.scheme == "https"
        if guvenli, ad.hasSuffix(".ts.net") {
            tur = .bilgisayar
        } else if guvenli, Self.tailscaleIP(ad), parmak == nil || parmak!.count == 43 {
            tur = .android
        } else {
            #if DEBUG
            guard ad == "localhost" else { return nil }
            tur = c.port == 8898 ? .bilgisayar : .android
            #else
            return nil
            #endif
        }
        self.adres = u
        self.kod = kod
        self.parmak = tur == .android ? parmak : nil
    }

    /// 100.64.0.0/10
    static func tailscaleIP(_ s: String) -> Bool {
        let p = s.split(separator: ".", omittingEmptySubsequences: false).compactMap { UInt8($0) }
        return p.count == 4 && s.filter { $0 == "." }.count == 3 && p[0] == 100 && (64...127).contains(p[1])
    }

    func bagla() async throws {
        struct Cevap: Decodable { let anahtar: String }
        Kimlik.bekle(adres, parmak)
        let oturum = Baglanti.yeniOturum()  // sertifika yalnız yeni bağlantıda sorulur: açık kalmış eskisi kullanılmasın
        defer {
            Kimlik.bekle(nil, nil)
            oturum.finishTasksAndInvalidate()
        }
        let veri = try await Baglanti.gonder(Baglanti.istek("esle", ["kod": kod, "tur": "iphone", "ad": "iPhone"], Bag(adres: adres, anahtar: "")), tur, oturum)
        guard let c = try? JSONDecoder().decode(Cevap.self, from: veri), !c.anahtar.isEmpty else { throw Hata(mesaj: tur.ayrilma + " anlaşılmayan cevap geldi") }
        let iz = Kimlik.gorulen ?? parmak
        guard tur == .bilgisayar || iz != nil || adres.scheme == "http" else { throw Hata(mesaj: "Android'in kimliği alınamadı, yeniden deneyin") }
        guard Bag.sakla(Bag(adres: adres, anahtar: c.anahtar, parmak: iz), tur) else { throw Hata(mesaj: "Telefona kaydedilemedi, yeniden deneyin") }
        Bag.kesildi(tur)
    }
}

/// Android'in sertifikasını kimse onaylamaz, kendi yaptığıdır: kimliği, eşlerken ezberlenen parmak izidir. Ötekiler iPhone'un olağan denetiminden geçer.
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
            guard let b = Bag.al(t) ?? Bag.kesilecek(t), let p = b.parmak, "\(b.adres.host ?? ""):\(b.adres.port ?? 443)" == yer else { continue }
            return p == gelen ? cevap(.useCredential, URLCredential(trust: guven)) : cevap(.cancelAuthenticationChallenge, nil)
        }
        cevap(.performDefaultHandling, nil)
    }
}
