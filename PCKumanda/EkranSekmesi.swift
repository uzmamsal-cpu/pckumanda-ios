import Photos
import SwiftUI

struct EkranSekmesi: View {
    struct Secim: Identifiable { let id: Int }
    @EnvironmentObject private var m: Merkez
    @Environment(\.scenePhase) private var evre
    @State private var ekranlar: [[Double]] = []
    @State private var engel: String?
    @State private var buyuk: Secim?
    @State private var gorunur = false
    @State private var yazi = ""
    @FocusState private var yaziyor: Bool

    var body: some View {
        Sayfa {
            if let engel {
                Not(engel)
            } else {
                ForEach(ekranlar.indices, id: \.self) { i in ekran(i) }
            }
            Baslik("Yazı gönder ya da al")
            TextField("Yazı ya da link", text: $yazi, axis: .vertical).lineLimit(2...6).focused($yaziyor)
                .padding(14).background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            HStack(spacing: 10) {
                Button("Gönder") {
                    yaziyor = false
                    m.yap { try await Baglanti.iste("yazi", ["metin": yazi]); m.bildir("Gönderildi, bilgisayarda Ctrl+V ile yapıştırın") }
                }.disabled(sade.isEmpty)
                Button("Linki aç") {
                    yaziyor = false
                    m.yap { try await Baglanti.iste("link", ["link": sade]); m.bildir("Bilgisayarda açılıyor") }
                }.disabled(!linkMi)
            }.buttonStyle(KartDugme())
            Button("Bilgisayarda kopyalananı al") { m.yap { try await kopyalananiAl() } }.buttonStyle(KartDugme())
        }
        .onAppear { gorunur = true }
        .onDisappear { gorunur = false }
        .tazelenir(buyuk == nil, aralik: 3) { await tazele() }
        .fullScreenCover(item: $buyuk) { s in BuyukEkran(sira: s.id, oranlar: ekranlar.indices.map(oran)).environmentObject(m) }
    }

    private func ekran(_ i: Int) -> some View {
        Button { buyuk = Secim(id: i) } label: {
            Canli(uc: gorunur && evre == .active && buyuk == nil ? "\(i)" : nil).aspectRatio(oran(i), contentMode: .fit)
                .background { ZStack { Color.black; ProgressView().tint(.white) } }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(i + 1). ekran, büyütmek için dokun")
    }

    private var sade: String { yazi.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var linkMi: Bool { sade.range(of: #"^https?://\S+$"#, options: [.regularExpression, .caseInsensitive]) != nil }

    private func oran(_ i: Int) -> CGFloat {
        guard ekranlar.indices.contains(i), ekranlar[i].count == 2, ekranlar[i][1] > 0 else { return 16 / 9 }
        return CGFloat(ekranlar[i][0] / ekranlar[i][1])
    }

    private func kopyalananiAl() async throws {
        let c: Metin = try await Baglanti.al("yazi")
        guard let metin = c.metin, !metin.isEmpty else { return m.bildir("Bilgisayarda kopyalanmış yazı yok") }
        UIPasteboard.general.string = metin
        m.bildir("Telefona kopyalandı: " + metin.prefix(80))
    }

    private func tazele() async {
        engel = await m.tazele {
            let c: Ekranlar = try await Baglanti.al("ekran")
            if c.ekranlar != ekranlar { ekranlar = c.ekranlar }
        }
    }
}

struct BuyukEkran: View {
    @EnvironmentObject var m: Merkez
    @Environment(\.dismiss) var kapat
    @Environment(\.scenePhase) var evre
    @State var sira: Int
    let oranlar: [CGFloat]
    @State var yazi: String? = nil
    @State var kaydediyor = false

    var body: some View {
        ZStack {
            Color.black
            ProgressView().tint(.white)
            YakinCanli(uc: evre == .active ? "\(sira)/buyuk" : nil, oran: oranlar.indices.contains(sira) ? oranlar[sira] : 16 / 9)
            if let yazi {
                Text(yazi).font(.subheadline.weight(.semibold)).foregroundColor(.white).padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color.black.opacity(0.75), in: Capsule()).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 24).allowsHitTesting(false)
            }
            VStack(spacing: 14) {
                dugme("xmark", "Küçült") { kapat() }
                Spacer()
                if oranlar.count > 1 { dugme("rectangle.on.rectangle", "Öteki ekran") { sira = (sira + 1) % oranlar.count } }
                dugme("square.and.arrow.down", "Kaydet") { kaydet() }.disabled(kaydediyor)
            }.padding(.vertical, 24).padding(.trailing, 14).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .ignoresSafeArea()
        .persistentSystemOverlays(.hidden).statusBarHidden()
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true  // bakarken telefon kendini kilitlemesin
            Temsilci.cevir(.landscape)
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            Temsilci.cevir(.portrait)
        }
        .tazelenir(aralik: 3) {
            let engel = await m.tazele { let _: Ekranlar = try await Baglanti.al("ekran") }
            if !kaydediyor { yazi = engel ?? (m.kopuk ? "Bilgisayara ulaşılamıyor" : nil) }
        }
    }

    private func dugme(_ simge: String, _ ad: String, _ is_: @escaping () -> Void) -> some View {
        Button(action: is_) {
            Image(systemName: simge).font(.system(size: 18, weight: .semibold)).foregroundColor(.white).frame(width: 48, height: 48)
                .background(Color.black.opacity(0.55), in: Circle()).overlay(Circle().stroke(Color.white.opacity(0.25)))
        }.accessibilityLabel(ad)
    }

    private func kaydet() {
        kaydediyor = true
        Task {
            do {
                let resim = try await Baglanti.iste("ekran/\(sira)/buyuk")
                try await PHPhotoLibrary.shared().performChanges { PHAssetCreationRequest.forAsset().addResource(with: .photo, data: resim, options: nil) }
                yazi = "Fotoğraflar'a kaydedildi"
            } catch {
                yazi = (error as? Hata)?.mesaj ?? "Kaydedilemedi: iPhone Ayarlar → PC Kumanda → Fotoğraflar"
            }
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            yazi = nil
            kaydediyor = false
        }
    }
}
