import SwiftUI

struct AndroidSayfasi: View {
    var body: some View {
        TabView {
            AndroidSekmesi().tabItem { Label("Ekran", systemImage: "candybarphone") }
            Gezgin(cihaz: .android).tabItem { Label("Dosyalar", systemImage: "folder") }
            AndroidBildirimleri().tabItem { Label("Bildirimler", systemImage: "bell") }
        }
    }
}

struct AndroidSekmesi: View {
    @EnvironmentObject private var m: Merkez
    @Environment(\.scenePhase) private var evre
    @State private var d: AndroidDurum?
    @State private var engel: String?
    @State private var gorunur = false
    @State private var yaziyor = false
    @State private var yazi = ""

    var body: some View {
        VStack(spacing: 8) {
            if let a = d?.arayan {
                HStack {
                    Label(a + " arıyor", systemImage: "phone.fill").font(.headline).lineLimit(1)
                    Spacer()
                    Button("Sustur") { arama("sustur") }.frame(minHeight: 44)
                    Button("Reddet", role: .destructive) { arama("reddet") }.frame(minHeight: 44)
                }.padding(.horizontal, 14).background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            ZStack {
                ProgressView()
                AndroidEkrani(etkin: gorunur && evre == .active, oran: d.map { $0.boy > 0 ? $0.en / $0.boy : 0.45 } ?? 0.45, yol: d?.yol == true, hata: { m.bildir($0) })
                if d?.kilitli == true { kilit }
                if let u = m.kopuk ? "Android'e ulaşılamıyor" : engel ?? (d?.dokunma == false ? "Android'de “Uzaktan dokunma” kapalı" : nil) {
                    Text(u).font(.subheadline.weight(.semibold)).foregroundColor(.white).multilineTextAlignment(.center).padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Color.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 14)).padding(16).allowsHitTesting(false)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            if d?.akici == false, d?.ekran == true, d?.kilitli == false, !m.kopuk {
                Text("Görüntü yavaş: Android'de ekran paylaşma sorusuna izin verin").font(.footnote).foregroundColor(.secondary).multilineTextAlignment(.center)
            }
            HStack(spacing: 6) {
                tus("chevron.backward", "Geri", "geri")
                tus("circle", "Ana ekran", "ana")
                tus("square.on.square", "Son açılanlar", "son")
                Button { yaziyor = true } label: { simge("keyboard") }.accessibilityLabel("Yazı yaz")
                Menu {
                    Button { bas("perde") } label: { Label("Android bildirimleri", systemImage: "bell") }
                    Button { caldir(d?.caliyor != true) } label: { d?.caliyor == true ? Label("Çalmayı durdur", systemImage: "speaker.slash") : Label("Android'i çaldır", systemImage: "speaker.wave.3") }
                    Button { bas("kilitle") } label: { Label("Android'i kilitle", systemImage: "lock") }
                } label: { simge("ellipsis") }.accessibilityLabel("Diğer")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8).background(Color(.systemGroupedBackground).ignoresSafeArea())
        .alert("Android'e yaz", isPresented: $yaziyor) {
            TextField("Yazı", text: $yazi)
            Button("Vazgeç", role: .cancel) {}
            Button("Yaz") {
                m.yap {
                    try await Baglanti.iste("yazi", ["metin": yazi], .android)
                    yazi = ""
                }
            }
        } message: { Text("Önce Android'de yazı kutusuna dokunun.") }
        .onAppear {
            gorunur = true
            EkranAcik.ayarla("android", true)  // bakarken iPhone kendini kilitlemesin
        }
        .onDisappear {
            gorunur = false
            EkranAcik.ayarla("android", false)
        }
        .tazelenir(aralik: 2) { await tazele() }
    }

    /// Android kilit ekranını kimseye göstermez, tuşlar bu yüzden burada. Basılanlar hiçbir yere yazılmaz.
    private var kilit: some View {
        VStack(spacing: 14) {
            Label("Android kilitli", systemImage: "lock.fill").font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(["1", "2", "3", "4", "5", "6", "7", "8", "9", "sil", "0", "tamam"], id: \.self) { t in
                    Button { bas(t) } label: {
                        switch t {
                        case "sil": Image(systemName: "delete.left").accessibilityLabel("Sil")
                        case "tamam": Image(systemName: "checkmark").accessibilityLabel("Tamam")
                        default: Text(t).font(.title2)
                        }
                    }
                }
            }
            Button("Ekranı aç") { bas("uyandir") }
        }
        .buttonStyle(KartDugme()).padding(20).frame(maxWidth: 340).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(.systemGroupedBackground))
    }

    private func arama(_ ne: String) {
        m.yap { try await Baglanti.iste("arama", ["is": ne], .android) }
    }

    private func caldir(_ ac: Bool) {
        m.yap {
            try await Baglanti.iste("cal", ["ac": ac], .android)
            m.bildir(ac ? "Çalıyor; kilidi açılınca susar" : "Susturuldu")
            await tazele()
        }
    }

    private func bas(_ t: String) {
        m.yap { try await Baglanti.iste("tus", ["tus": t], .android) }
    }

    private func tus(_ ad: String, _ okunus: String, _ t: String) -> some View {
        Button { bas(t) } label: { simge(ad) }.accessibilityLabel(okunus)
    }

    private func simge(_ ad: String) -> some View {
        Image(systemName: ad).font(.system(size: 18, weight: .medium)).foregroundColor(.primary).frame(maxWidth: .infinity, minHeight: 46)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func tazele() async {
        engel = await m.tazele {
            let yeni: AndroidDurum = try await Baglanti.al("durum", nil, .android)
            if yeni != d { d = yeni }
        }
    }
}

/// Android'in canlı ekranı; parmak orada da aynı yere dokunur
struct AndroidEkrani: UIViewRepresentable {
    let etkin: Bool, oran: Double, yol: Bool, hata: (String) -> Void

    func makeUIView(context _: Context) -> Gorunum { Gorunum() }

    func updateUIView(_ g: Gorunum, context _: Context) {
        g.fare.hata = hata
        g.oran = oran
        g.yol = yol
        g.canli.ayarla(etkin ? "0" : nil, .android)
        g.setNeedsLayout()
    }

    static func dismantleUIView(_ g: Gorunum, coordinator _: ()) { g.canli.ayarla(nil) }

    final class Gorunum: UIView {
        let canli = CanliGorunum(), fare = Fare("dokun", .android)
        var oran = 0.45, yol = false  // yol: Android 1.7 ve sonrası

        init() {
            super.init(frame: .zero)
            addSubview(canli)
            canli.layer.cornerRadius = 16
            canli.clipsToBounds = true
            isAccessibilityElement = true
            accessibilityLabel = "Android ekranı"
            accessibilityTraits = .allowsDirectInteraction
        }

        @available(*, unavailable) required init?(coder _: NSCoder) { fatalError("kullanılmaz") }

        override func layoutSubviews() {
            super.layoutSubviews()
            let en: CGFloat = min(bounds.width, bounds.height * CGFloat(oran))
            let boy: CGFloat = en / CGFloat(oran)
            canli.frame = CGRect(x: (bounds.width - en) / 2, y: (bounds.height - boy) / 2, width: en, height: boy)
        }

        private func yer(_ t: UITouch) -> CGPoint {
            let p = t.location(in: canli), b = canli.bounds
            return CGPoint(x: min(max(p.x / max(b.width, 1), 0), 1), y: min(max(p.y / max(b.height, 1), 0), 1))
        }

        private var basili = false, son = CGPoint.zero

        override func touchesBegan(_ t: Set<UITouch>, with _: UIEvent?) {
            guard let t = t.first, canli.frame.contains(t.location(in: self)) else { return }
            basili = true
            son = yer(t)
            yol ? fare.parmak("bas", son) : fare.yolla("bas", 0, son)
        }

        override func touchesMoved(_ t: Set<UITouch>, with _: UIEvent?) {
            guard basili, let t = t.first else { return }
            son = yer(t)
            yol ? fare.parmak("git", son) : fare.yolla("git", 0, son)
        }

        override func touchesEnded(_: Set<UITouch>, with _: UIEvent?) { birak() }
        override func touchesCancelled(_: Set<UITouch>, with _: UIEvent?) { birak() }

        private func birak() {
            guard basili else { return }
            basili = false
            yol ? fare.parmak("birak", son) : fare.yolla("birak", 0)
        }
    }
}

struct AndroidBildirimleri: View {
    @EnvironmentObject private var m: Merkez
    @State private var d: AndroidHaberleri?
    @State private var durum: AndroidDurum?
    @State private var engel: String?
    @State private var acik = Haberci.ortak.acik(.android)
    @State private var cevaplanan: AndroidHaberleri.Haber?
    @State private var cevap = ""

    var body: some View {
        Sayfa(tur: .android) {
            Kart {
                Toggle("Bu iPhone'a da gelsin", isOn: Binding(get: { acik }, set: { sec($0) })).padding(.horizontal, 14).frame(minHeight: 52)
            }
            if durum?.bildirim == false { Not("Android'de bildirimler durdurulmuş ya da “Bildirimleri okuma” kapalı.") }
            if let engel { Not(engel) }
            if let d {
                if d.haberler.isEmpty { Not("Henüz bildirim yok. Hangi uygulamalardan geleceği Android'de seçilir.") }
                ForEach(d.haberler) { h in
                    Kart {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(h.saat + " · " + h.uygulama).font(.footnote).foregroundColor(.secondary)
                            if !h.baslik.isEmpty { Text(h.baslik).font(.headline) }
                            if !h.yazi.isEmpty { Text(h.yazi) }
                            if h.cevap == true { Button("Cevapla") { cevaplanan = h }.font(.headline).frame(minHeight: 44) }
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    }.accessibilityElement(children: h.cevap == true ? .contain : .combine)
                }
            } else if engel == nil, !m.kopuk {
                Bekleme()
            }
        }
        .tazelenir { await tazele() }
        .alert(cevaplanan?.baslik ?? "", isPresented: Binding(get: { cevaplanan != nil }, set: { if !$0 { cevaplanan = nil } }), presenting: cevaplanan) { h in
            TextField("Cevap yaz", text: $cevap)
            Button("Vazgeç", role: .cancel) { cevap = "" }
            Button("Gönder") {
                m.yap {
                    try await Baglanti.iste("cevap", ["no": h.no, "metin": cevap], .android)
                    cevap = ""
                    m.bildir("Gönderildi")
                }
            }
        } message: { Text($0.yazi) }
    }

    private func sec(_ ac: Bool) {
        m.yap {
            if ac { try await Haberci.ortak.ac(.android) } else { Haberci.ortak.kapat(.android) }
            acik = ac
        }
    }

    private func tazele() async {
        acik = Haberci.ortak.acik(.android)
        engel = await m.tazele {
            let yeni: AndroidHaberleri = try await Baglanti.al("haber", nil, .android)
            if yeni != d { d = yeni }
            durum = try await Baglanti.al("durum", nil, .android)
        }
    }
}
