import SwiftUI

struct SesSekmesi: View {
    @EnvironmentObject private var m: Merkez
    @State private var d: Sesler?
    @State private var engel: String?
    @State private var degisim = 0  // telefondan her değişiklikte artar: yoldaki eski cevap çubuğu geri atmasın

    var body: some View {
        Sayfa {
            if let engel { Not(engel) }
            if let d {
                Baslik("Bilgisayar")
                Kart { SesCubugu(ad: nil, seviye: d.ana.seviye, sessiz: d.ana.sessiz) { degisim += 1 } }
                Kart { cikisSecimi(d) }
                Baslik("Müzik")
                if let c = d.calan { Not(c).lineLimit(1) }
                HStack(spacing: 10) {
                    tus("onceki", "backward.end.fill", "Önceki")
                    tus("oynat", "playpause.fill", "Oynat ya da durdur")
                    tus("sonraki", "forward.end.fill", "Sonraki")
                }.buttonStyle(KartDugme())
                if !d.uygulamalar.isEmpty || d.secimVar {
                    Baslik("Uygulamalar")
                    Kart {
                        ForEach(d.uygulamalar) { u in
                            if u.id != d.uygulamalar.first?.id { Divider().padding(.leading, 14) }
                            HStack(spacing: 0) {
                                SesCubugu(ad: u.ad, seviye: u.seviye, sessiz: u.sessiz) { degisim += 1 }
                                if let duy = u.duy { kulaklik(u.ad, duy) }
                            }
                        }
                        ForEach(d.duyKapali ?? [], id: \.self) { ad in
                            HStack(spacing: 0) {
                                Text(ad + " kapalı").font(.subheadline).foregroundColor(.secondary).lineLimit(1).padding(.leading, 14)
                                Spacer()
                                kulaklik(ad, true)
                            }
                        }
                    }
                    Not(d.secimVar ? "Konuşurken yalnız kulaklığı mavi olanları duyarsınız." : "Konuşurken hepsini duyarsınız. Seçmek için kulaklığa dokunun.")
                }
            } else if engel == nil {
                Bekleme()
            }
        }
        .tazelenir(aralik: 3) { await tazele() }
    }

    private func kulaklik(_ ad: String, _ acik: Bool) -> some View {
        Button {
            degisim += 1
            m.yap {
                try await Baglanti.iste("duy", ["ad": ad, "ac": !acik])
                await tazele()
            }
        } label: {
            Image(systemName: "headphones").foregroundColor(acik ? .white : .secondary).frame(width: 36, height: 36)
                .background(acik ? Color.accentColor : .clear, in: Circle()).frame(width: 52, height: 52).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(ad + " konuşurken duyulsun").accessibilityAddTraits(acik ? .isSelected : [])
    }

    private func cikisSecimi(_ d: Sesler) -> some View {
        Menu {
            ForEach(d.cikislar) { c in
                Button { cikis(c.id) } label: {
                    if c.secili { Label(c.ad, systemImage: "checkmark") } else { Text(c.ad) }
                }
            }
        } label: {
            HStack {
                Image(systemName: "hifispeaker").foregroundColor(.secondary)
                Text(d.cikislar.first { $0.secili }?.ad ?? "Ses çıkışı").foregroundColor(.primary).lineLimit(1)
                Spacer()
                Image(systemName: "chevron.up.chevron.down").foregroundColor(.secondary)
            }.padding(.horizontal, 14).frame(minHeight: 52).contentShape(Rectangle())
        }.accessibilityLabel("Ses çıkışı")
    }

    private func tazele() async {
        engel = await m.tazele {
            let once = degisim
            let yeni: Sesler = try await Baglanti.al("ses")
            if once == degisim, yeni != d { d = yeni }
        }
    }

    private func tus(_ t: String, _ simge: String, _ ad: String) -> some View {
        Button { m.yap { try await Baglanti.iste("tus", ["tus": t]) } } label: { Image(systemName: simge).font(.title3) }.accessibilityLabel(ad)
    }

    private func cikis(_ id: String) {
        degisim += 1
        m.yap {
            try await Baglanti.iste("cikis", ["id": id])
            await tazele()
        }
    }
}

struct SesCubugu: View {
    @EnvironmentObject var m: Merkez
    let ad: String?, seviye: Int, sessiz: Bool, degisti: () -> Void  // ad nil: bilgisayarın sesi
    @State var deger = 0.0
    @State var kapali = false
    @State var basili = false
    @State var bekleyen: Int? = nil
    @State var gidiyor = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let ad { Text(ad).font(.subheadline).lineLimit(1).padding(.top, 8) }
            HStack(spacing: 10) {
                Button { sessizAyarla(!kapali) } label: {
                    Image(systemName: kapali ? "speaker.slash.fill" : "speaker.wave.2.fill").foregroundColor(kapali ? .red : .secondary)
                        .frame(width: 36, height: 48).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(adi + " sessiz").accessibilityAddTraits(kapali ? .isSelected : [])
                Slider(value: Binding(get: { deger }, set: { gonder($0) }), in: 0...100, step: 1) { b in
                    basili = b
                    degisti()
                }.accessibilityLabel(adi + " sesi")
                Text("\(Int(deger))").monospacedDigit().foregroundColor(.secondary).frame(width: 34, alignment: .trailing)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 2)
        .onAppear { esitle() }
        .onChange(of: seviye) { _ in esitle() }
        .onChange(of: sessiz) { _ in esitle() }
    }

    private var adi: String { ad ?? "Bilgisayar" }
    private var kimin: Any { ad.map { $0 as Any } ?? NSNull() }

    private func esitle() {
        guard !basili, !gidiyor else { return }
        deger = Double(seviye)
        kapali = sessiz
    }

    private func sessizAyarla(_ yeni: Bool) {
        kapali = yeni
        degisti()
        m.yap {
            do { try await Baglanti.iste("ses", ["ad": kimin, "sessiz": yeni]) } catch {
                kapali = !yeni
                throw error
            }
            degisti()
        }
    }

    private func gonder(_ yeni: Double) {  // parmak kayarken yalnız son değer gider
        guard yeni != deger else { return }
        deger = yeni
        bekleyen = Int(yeni)
        degisti()
        guard !gidiyor else { return }
        gidiyor = true
        Task {
            do {
                while let v = bekleyen {
                    bekleyen = nil
                    try await Baglanti.iste("ses", ["ad": kimin, "seviye": v])
                    kapali = false
                    degisti()
                }
                gidiyor = false
            } catch {
                bekleyen = nil
                gidiyor = false
                if let h = error as? Hata { m.bildir(h.mesaj) }
                esitle()  // gönderilemedi: çubuk gerçek düzeye döner
            }
        }
    }
}
