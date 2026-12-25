import AVFoundation
import SwiftUI

/// Yeni cihaz: kare kodu okut ya da adresiyle kodunu yaz
struct BagSayfasi: View {
    let baglan: (Davet, _ kameradan: Bool) -> Void, yanlisKod: () -> Void
    @State private var izin = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var adres = ""
    @State private var kod = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("Cihaz bağla").font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 44).overlay(alignment: .trailing) { RehberDugmesi() }
                Text("Bilgisayarda ya da Android'de PC Kumanda'yı açın, kodu gösterip buraya okutun.").multilineTextAlignment(.center).foregroundColor(.secondary)
                ZStack {
                    Color.black
                    if izin == .authorized {
                        Kamera { u in if let d = Davet(u) { baglan(d, true) } else { yanlisKod() } }
                    } else if izin != .notDetermined {
                        Text("Kamera izni yok: iPhone Ayarlar → PC Kumanda → Kamera").multilineTextAlignment(.center).foregroundColor(.white).padding()
                    }
                }.aspectRatio(1.3, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous)).accessibilityLabel("Kare kod kamerası")
                Text("ya da yazın").foregroundColor(.secondary)
                Kart {
                    TextField("Adres", text: $adres).keyboardType(.URL).padding(14)
                    Divider().padding(.leading, 14)
                    TextField("Kod", text: $kod).textInputAutocapitalization(.characters).padding(14)
                }.autocorrectionDisabled().textInputAutocapitalization(.never)
                Button("Bağlan") {
                    if let d = Davet(yazilan: adres, kod: kod) { baglan(d, true) } else { yanlisKod() }
                }.buttonStyle(KartDugme(secili: true)).disabled(adres.isEmpty || kod.isEmpty)
            }.padding(24).frame(maxWidth: 480).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively).background(Color(.systemGroupedBackground).ignoresSafeArea())
        .task {
            _ = await AVCaptureDevice.requestAccess(for: .video)
            izin = AVCaptureDevice.authorizationStatus(for: .video)
        }
    }
}

/// Bütün bağlar, her biri buradan kesilir
struct BagliCihazlar: View {
    @EnvironmentObject private var m: Merkez
    @Environment(\.dismiss) private var kapat
    @Binding var bagli: Set<Tur>
    @State private var ikili = false  // bilgisayar ile Android birbirine bağlı mı

    var body: some View {
        NavigationStack {
            List {
                Section("Bu iPhone") {
                    ForEach(Tur.allCases.filter(bagli.contains)) { t in
                        satir(t.ad, t.simge) {
                            guard await m.sor(t.yonelme + " bağlantı kesilsin mi?", "Yeniden bağlanmak için kod gerekir.", "Kes") else { return }
                            if t == .bilgisayar { Konusma.ortak.kapat() }
                            Bag.kes(t)
                            Haberci.ortak.kapat(t)
                            bagli.remove(t)
                            await Kesme.bekleyenleriYolla()
                            m.bildir(Bag.kesilecek(t) == nil ? "Kesildi ✓" : "Bu iPhone'dan silindi. " + t.yonelme + " ulaşılınca orada da silinecek.")
                            if bagli.isEmpty { kapat() }
                        }
                    }
                }
                if ikili {
                    Section("Birbirine bağlı") {
                        satir("Bilgisayar ve Android", "link") {
                            guard await m.sor("Bilgisayar ile Android ayrılsın mı?", "Yeniden bağlanmak için kod gerekir.", "Kes") else { return }
                            var oldu = false
                            for (t, kim) in [(Tur.bilgisayar, "android"), (.android, "pc")] where bagli.contains(t) {
                                if (try? await Baglanti.iste("cihazlar", ["kes": kim], t)) != nil { oldu = true }
                            }
                            guard oldu else { throw Hata(mesaj: "İkisine de ulaşılamadı, yeniden deneyin") }
                            m.bildir("Kesildi ✓")
                            await tazele()
                        }
                    }
                }
            }
            .navigationTitle("Bağlı cihazlar").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Bitti") { kapat() } } }
            .tazelenir { await tazele() }
        }
        .sorular()
    }

    private func satir(_ ad: String, _ simge: String, _ kes: @escaping @MainActor () async throws -> Void) -> some View {
        HStack {
            Label(ad, systemImage: simge)
            Spacer()
            Button("Kes", role: .destructive) { m.yap(kes) }.buttonStyle(.borderless).accessibilityLabel(ad + " bağlantısını kes")
        }.frame(minHeight: 44)
    }

    private func tazele() async {
        var bagliMi = false
        for (t, kim) in [(Tur.bilgisayar, "android"), (.android, "pc")] where bagli.contains(t) {
            if let c: Cihazlar = try? await Baglanti.al("cihazlar", nil, t), c.cihazlar.contains(where: { $0.tur == kim }) { bagliMi = true }
        }
        ikili = bagliMi
    }
}

enum Kesme {
    /// Kesilirken ulaşılamayan cihaza sonradan söylenir: orada da silinsin
    static func bekleyenleriYolla() async {
        for t in Tur.allCases {
            guard let b = Bag.kesilecek(t) else { continue }
            do {
                _ = try await Baglanti.gonder(Baglanti.istek("cihazlar", ["kes": "iphone"], b), t)
                Bag.kesildi(t)
            } catch {
                if let h = error as? Hata, !h.kopuk { Bag.kesildi(t) }  // o cihaz bizi zaten tanımıyor
            }
        }
    }
}
