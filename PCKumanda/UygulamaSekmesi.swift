import SwiftUI

/// Ekran sekmesinde önizlemenin altındaki açık programlar ve kısayollar
struct UygulamaListesi: View {
    let etkin: Bool
    @EnvironmentObject private var m: Merkez
    @State private var d: Uygulamalar?
    @State private var engel: String?
    @State private var gecikme: Int?  // ms
    @State private var haber = Haberci.ortak.acik(.bilgisayar)
    @State private var duzenler = Duzenler.oku()
    @State private var yeniDuzen = false
    @State private var bakilan: Uygulamalar.Acik?
    @State private var resimler: [Int: Data] = [:]  // pencere → küçük görüntüsü
    @State private var aranan = ""
    @State private var programlar: [String] = []  // masaüstünde olmayanlar; aramaya girince okunur
    @FocusState private var araniyor: Bool
    @AppStorage("sik") private var sikVeri = Data()  // ad → bu telefondan kaç kez açıldı

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let engel { Not(engel) }
            if let d {
                Baslik("Açık olanlar")
                Text((gecikme.map { "\($0) ms · " } ?? "") + "RAM %\(d.toplam.bellek) · CPU %\(d.toplam.islemci) · GPU %\(d.toplam.gpu)")
                    .font(.footnote.monospacedDigit()).foregroundColor(.secondary).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 4)
                Kart {
                    ForEach(d.acik) { u in
                        if u.id != d.acik.first?.id { Divider().padding(.leading, 14) }
                        satir(u)
                    }
                }
                if !d.kapanan.isEmpty { Not("Kapandı: " + d.kapanan.joined(separator: ", ")) }
                Baslik("Aç")
                if !duzenler.isEmpty {
                    Kart {
                        ForEach(duzenler) { z in
                            if z.id != duzenler.first?.id { Divider().padding(.leading, 14) }
                            duzenSatiri(z)
                        }
                    }
                }
                Kart {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").foregroundColor(.secondary).accessibilityHidden(true)
                        TextField("Program ara", text: $aranan).focused($araniyor).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.done)
                        if !aranan.isEmpty {
                            Button { aranan = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(.secondary).frame(width: 44, height: 44) }.buttonStyle(.plain).accessibilityLabel("Aramayı temizle")
                        }
                    }.padding(.leading, 14).frame(minHeight: 48)
                }
                let bulunan = (sirali(d.kisayollar) + (aranan.allSatisfy(\.isWhitespace) ? [] : programlar)).filter { Self.uyar($0, aranan) }
                if bulunan.isEmpty && !aranan.isEmpty { Not("Böyle bir program yok") }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                    ForEach(bulunan, id: \.self) { ad in
                        Button { ac(ad) } label: { KisayolEtiketi(ad: ad) }.buttonStyle(KartDugme(hiza: .leading)).accessibilityLabel(ad)
                    }
                }
                Button("Hazır düzen oluştur") { yeniDuzen = true }.buttonStyle(KartDugme(renk: .accentColor))
            } else if engel == nil {
                Bekleme()
            }
        }
        .tazelenir(etkin) { await tazele() }
        .tazelenir(etkin, aralik: 5) {  // küçük bir isteğin telefondan bilgisayara gidip dönmesi
            let bas = Date()
            gecikme = (try? await Baglanti.iste("kayit")) == nil ? nil : Int(Date().timeIntervalSince(bas) * 1000)
        }
        .onChange(of: araniyor) { a in
            guard a else { return }
            Task { if let p: Programlar = try? await Baglanti.al("programlar") { programlar = p.programlar } }
        }
        .tazelenir(etkin && d != nil && bakilan == nil, aralik: 10) { await resimleriTazele() }
        .sheet(item: $bakilan) { u in PencereOnizleme(u: u, one: { one(u) }, kucult: { kucult(u) }).sorular().environmentObject(m) }
        .sheet(isPresented: $yeniDuzen) {
            DuzenYap(kisayollar: d?.kisayollar ?? []) { z in
                duzenler.removeAll { $0.ad == z.ad }
                duzenler.append(z)
                Duzenler.yaz(duzenler)
            }
        }
    }

    private func satir(_ u: Uygulamalar.Acik) -> some View {
        HStack(spacing: 0) {
            Button { bakilan = u } label: {
                ZStack {
                    Color(.tertiarySystemFill)
                    if let r = resimler[u.pencere].flatMap(UIImage.init) { Image(uiImage: r).resizable().scaledToFit() } else { Image(systemName: "macwindow").foregroundColor(.secondary) }
                }.frame(width: 60, height: 40).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous)).padding(.trailing, 10).frame(minHeight: 48).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(u.ad + " önizle")
            Button { one(u) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(u.ad).lineLimit(1)
                    if u.donuk { Text("Yanıt vermiyor").font(.footnote).foregroundColor(.red) }
                    if u.baslik != u.ad { Text(u.baslik).font(.footnote).foregroundColor(.secondary).lineLimit(1) }
                    Text(String(format: "%.1f", u.gb).replacingOccurrences(of: ".", with: ",") + " GB · CPU %\(u.islemci) · GPU %\(u.gpu)").font(.footnote.monospacedDigit()).foregroundColor(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                }.frame(maxWidth: .infinity, minHeight: 48, alignment: .leading).padding(.vertical, 6).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(u.ad + ", " + u.baslik).accessibilityHint("Öne getirir")
            if let secili = u.haber { zil(u, secili && haber) }
            Button { kucult(u) } label: { Image(systemName: "minus").foregroundColor(.secondary).frame(width: 40, height: 48).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel(u.ad + " küçült")
            carpi(u.ad + " kapat") { m.yap { try await bitir(u) } }
        }.padding(.leading, 10)
    }

    private func one(_ u: Uygulamalar.Acik) {
        m.yap { try await Baglanti.iste("one", ["pid": u.pid, "ad": u.ad, "pencere": u.pencere]); m.bildir(u.ad + " öne geldi") }
    }

    private func kucult(_ u: Uygulamalar.Acik) {
        m.yap { try await Baglanti.iste("kucult", ["pid": u.pid, "ad": u.ad, "pencere": u.pencere]); m.bildir(u.ad + " küçültüldü") }
    }

    private func resimleriTazele() async {
        let acik = d?.acik ?? []
        resimler = resimler.filter { r in acik.contains { $0.pencere == r.key } }
        for u in acik {
            do {
                if let yeni = try await PencereResmi.al(u.pencere, eski: resimler[u.pencere]) { resimler[u.pencere] = yeni }
            } catch let h as Hata where !h.kopuk {
                resimler[u.pencere] = nil  // küçültülmüş ya da kapanmış
            } catch { return }
        }
    }

    private func zil(_ u: Uygulamalar.Acik, _ acik: Bool) -> some View {
        Button { m.yap { try await haberSec(u, !acik) } } label: {
            Image(systemName: acik ? "bell.fill" : "bell").foregroundColor(acik ? .accentColor : .secondary).frame(width: 40, height: 48).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(u.ad + " kapanınca bildir").accessibilityValue(acik ? "Açık" : "Kapalı")
    }

    private func carpi(_ ad: String, _ is_: @escaping () -> Void) -> some View {
        Button(action: is_) { Image(systemName: "xmark").foregroundColor(.secondary).frame(width: 48, height: 48).contentShape(Rectangle()) }
            .buttonStyle(.plain).accessibilityLabel(ad)
    }

    private func duzenSatiri(_ z: Duzen) -> some View {
        HStack(spacing: 4) {
            Button { m.yap { try await duzenAc(z) } } label: {
                HStack(spacing: 12) {
                    Image(systemName: "play.fill").foregroundColor(.accentColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(z.ad)
                        Text(z.programlar.joined(separator: ", ")).font(.footnote).foregroundColor(.secondary).lineLimit(1)
                    }
                }.frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(z.ad + " düzenini aç")
            carpi(z.ad + " düzenini sil") {
                m.yap {
                    guard await m.sor(z.ad + " düzeni silinsin mi?", "Programlar silinmez.", "Sil") else { return }
                    duzenler.removeAll { $0.ad == z.ad }
                    Duzenler.yaz(duzenler)
                }
            }
        }.padding(.leading, 14)
    }

    private var sik: [String: Int] { (try? JSONDecoder().decode([String: Int].self, from: sikVeri)) ?? [:] }

    private func sirali(_ hepsi: [String]) -> [String] {  // en çok açılan dört program başta
        let s = sik
        let ilk = Array(hepsi.filter { s[$0] != nil }.sorted { s[$0]! > s[$1]! }.prefix(4))
        return ilk + hepsi.filter { !ilk.contains($0) }
    }

    private func tazele() async {
        haber = Haberci.ortak.acik(.bilgisayar)
        engel = await m.tazele {
            let yeni: Uygulamalar = try await Baglanti.al("uygulama")
            if yeni != d { d = yeni }
        }
    }

    /// Büyük küçük harf ve Türkçe harf farkı aranmaz: "ses degis" Ses Değiştirici'yi bulur
    static func uyar(_ ad: String, _ aranan: String) -> Bool {
        func duz(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).replacingOccurrences(of: "ı", with: "i").trimmingCharacters(in: .whitespaces) }
        return aranan.allSatisfy(\.isWhitespace) || duz(ad).contains(duz(aranan))
    }

    private func ac(_ ad: String) {
        aranan = ""
        araniyor = false
        m.yap {
            try await Baglanti.iste("ac", ["ad": ad])
            m.bildir(ad + " açılıyor")
            var s = sik
            s[ad, default: 0] += 1
            sikVeri = (try? JSONEncoder().encode(s)) ?? Data()
        }
    }

    private func haberSec(_ u: Uygulamalar.Acik, _ ac: Bool) async throws {
        if ac, !Haberci.ortak.acik(.bilgisayar) { try await Haberci.ortak.ac(.bilgisayar) }
        let c: Kalan = try await Baglanti.al("haberli", ["pid": u.pid, "ac": ac])
        if c.kalan == 0 { Haberci.ortak.kapat(.bilgisayar) }
        m.bildir(ac ? u.ad + " kapanınca bildirim gelecek" : u.ad + " bildirimi kapandı")
        await tazele()
    }

    private func bitir(_ u: Uygulamalar.Acik) async throws {
        let ad = u.baslik == u.ad ? u.ad : "\(u.ad) (\(u.baslik.prefix(60)))"  // aynı adlı iki satır karışmasın
        guard await m.sor(ad + " kapansın mı?", "Kaydedilmemiş iş kaybolabilir.", "Kapat") else { return }
        m.bildir(ad + " kapatılıyor")
        func iste(_ zorla: Bool) async throws -> String {
            let c: Sonuc = try await Baglanti.al("bitir", ["pid": u.pid, "ad": u.ad, "pencere": u.pencere, "zorla": zorla])
            return c.sonuc
        }
        var sonuc = try await iste(false)
        var evet = false
        if sonuc == "acik" {
            let neden = u.donuk ? "" : "Kaydetmeyi soruyor olabilir. "
            let hepsi = u.adet > 1 ? "Zorlanırsa \(u.adet) penceresi de kapanır. " : ""
            evet = await m.sor(ad + (u.donuk ? " yanıt vermiyor" : " kapanmadı"), neden + hepsi + "Kaydedilmemiş iş kaybolur.", "Zorla kapat")
        } else if sonuc == "arka" {
            evet = await m.sor(ad + " arka planda çalışıyor", "Kapanıyor ya da kaydediyor da olabilir. Zorlanırsa süren görüşme, indirme ya da kayıt kesilir.", "Zorla kapat")
        }
        if evet {
            sonuc = try await iste(true)
            if sonuc == "arka" { return m.bildir(ad + " kapanıyor") }
        }
        switch sonuc {
        case "kapandi": m.bildir(ad + " kapandı")
        case "arka": m.bildir(ad + " arka planda çalışıyor")
        case "yok": m.bildir("Liste değişmiş, yeniden deneyin")
        default: m.bildir(ad + " hâlâ açık")
        }
        await tazele()
    }

    private func duzenAc(_ z: Duzen) async throws {
        m.bildir(z.ad + " açılıyor")
        let c: Uygulamalar = try await Baglanti.al("uygulama")
        let acik = c.acik.map { $0.ad.lowercased() }
        var olmayan: [String] = []
        for p in z.programlar where !Duzenler.acikMi(p, acik) {
            do { try await Baglanti.iste("ac", ["ad": p]) } catch {
                guard let h = error as? Hata, !h.kopuk else { throw error }
                olmayan.append(p)
            }
        }
        m.bildir(olmayan.isEmpty ? z.ad + " açıldı" : "Açılamadı: " + olmayan.joined(separator: ", "))
    }
}

struct KisayolEtiketi: View {
    let ad: String
    @State var resim: UIImage? = nil
    static let bellek = NSCache<NSString, UIImage>()

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let resim { Image(uiImage: resim).resizable().scaledToFit() } else { Color.clear }
            }.frame(width: 32, height: 32)
            Text(ad).multilineTextAlignment(.leading).lineLimit(3).minimumScaleFactor(0.85)
        }
        .task {
            if let r = Self.bellek.object(forKey: ad as NSString) {
                resim = r
            } else if let veri = try? await Baglanti.iste("simge/" + ad), let r = UIImage(data: veri) {
                Self.bellek.setObject(r, forKey: ad as NSString)
                resim = r
            }
        }
    }
}

// MARK: hazır düzenler (yalnız bu telefonda durur)

struct Duzen: Codable, Identifiable {
    let ad: String, programlar: [String]
    var id: String { ad }
}

enum Duzenler {
    static func oku() -> [Duzen] { UserDefaults.standard.data(forKey: "duzenler").flatMap { try? JSONDecoder().decode([Duzen].self, from: $0) } ?? [] }
    static func yaz(_ d: [Duzen]) { UserDefaults.standard.set(try? JSONEncoder().encode(d), forKey: "duzenler") }

    /// Kısayol adı ile pencere adı biraz farklı olabilir ("Opera GX tarayıcı" = "Opera GX Internet Browser"). acik: küçük harfli adlar
    static func acikMi(_ program: String, _ acik: [String]) -> Bool {
        let p = program.lowercased(), bas = p.split(separator: " ").prefix(2).joined(separator: " ")
        return acik.contains { $0.hasPrefix(bas) || p.hasPrefix($0) }
    }
}

struct DuzenYap: View {
    let kisayollar: [String], kaydet: (Duzen) -> Void
    @Environment(\.dismiss) var kapat
    @State var ad = "Oyun"
    @State var secili: Set<String> = []

    var body: some View {
        NavigationStack {
            List {
                Section("Düzenin adı") { TextField("Ad", text: $ad) }
                Section("Birlikte açılacaklar") {
                    ForEach(kisayollar, id: \.self) { k in
                        Button { if secili.remove(k) == nil { secili.insert(k) } } label: {
                            HStack {
                                KisayolEtiketi(ad: k).foregroundColor(.primary)
                                Spacer()
                                Image(systemName: secili.contains(k) ? "checkmark.circle.fill" : "circle").foregroundColor(secili.contains(k) ? .accentColor : .secondary)
                            }
                        }.accessibilityLabel(k).accessibilityAddTraits(secili.contains(k) ? .isSelected : [])
                    }
                }
            }
            .navigationTitle("Hazır düzen").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { kapat() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Kaydet") {
                        kaydet(Duzen(ad: temizAd, programlar: kisayollar.filter { secili.contains($0) }))
                        kapat()
                    }.disabled(secili.isEmpty || temizAd.isEmpty)
                }
            }
        }
    }

    private var temizAd: String { String(ad.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30)) }
}
