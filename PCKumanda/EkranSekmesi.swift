import Photos
import SwiftUI

struct EkranSekmesi: View {
    @EnvironmentObject private var m: Merkez
    @Environment(\.scenePhase) private var evre
    @State private var ekranlar: [[Double]] = []
    @State private var engel: String?
    @State private var buyuk = false
    @State private var sira = 0
    @State private var kip = Kip.bak  // saklanmaz: uygulama her açılışta yalnız bakar, yanlışlıkla tıklanmaz
    @State private var gorunur = false
    @State private var klavye = false

    var body: some View {
        Sayfa {
            if let engel { Not(engel) }
            UygulamaListesi(etkin: !buyuk)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if engel == nil, !ekranlar.isEmpty { onizleme }
        }
        .onAppear { gorunur = true }
        .onDisappear { (gorunur, klavye) = (false, false) }
        .onChange(of: buyuk) { if $0 { klavye = false } }
        .tazelenir(!buyuk, aralik: 3) { await tazele() }
        .fullScreenCover(isPresented: $buyuk) { BuyukEkran(sira: $sira, kip: $kip, oranlar: ekranlar.indices.map(oran)).environmentObject(m) }
    }

    private var onizleme: some View {
        VStack(spacing: 8) {
            YakinCanli(ekran: sira, etkin: gorunur && evre == .active && !buyuk, oran: oran(sira), kip: kip, klavye: $klavye, hata: { m.bildir($0) }, dokunuldu: { buyuk = true })
                .aspectRatio(oran(sira), contentMode: .fit)
                .background { ZStack { Color.black; ProgressView().tint(.white) } }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            HStack(spacing: 4) {
                Picker("Dokununca", selection: $kip) { ForEach(Kip.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                kucuk("keyboard", "Klavye") { klavye.toggle() }
                KayitDugmesi(ekran: sira, buyuk: false) { m.bildir($0) }
                if ekranlar.count > 1 { kucuk("rectangle.on.rectangle", "Öteki ekran") { sira = (sira + 1) % ekranlar.count } }
                kucuk("arrow.up.left.and.arrow.down.right", "Büyüt") { buyuk = true }
            }
        }
        .frame(maxWidth: 640).padding(.horizontal, 16).padding(.vertical, 6).frame(maxWidth: .infinity).background(.bar)
    }

    private func kucuk(_ simge: String, _ ad: String, _ is_: @escaping () -> Void) -> some View {
        Button(action: is_) { Image(systemName: simge).frame(width: 40, height: 44).contentShape(Rectangle()) }.accessibilityLabel(ad)
    }

    private func oran(_ i: Int) -> CGFloat {
        guard ekranlar.indices.contains(i), ekranlar[i].count == 2, ekranlar[i][1] > 0 else { return 16 / 9 }
        return CGFloat(ekranlar[i][0] / ekranlar[i][1])
    }

    private func tazele() async {
        engel = await m.tazele {
            let c: Ekranlar = try await Baglanti.al("ekran")
            if c.ekranlar != ekranlar { ekranlar = c.ekranlar }
            if sira >= ekranlar.count { sira = 0 }
        }
    }
}

struct BuyukEkran: View {
    @EnvironmentObject var m: Merkez
    @Environment(\.dismiss) var kapat
    @Environment(\.scenePhase) var evre
    @Environment(\.verticalSizeClass) var boyutu  // dikte üst köşe saatin yanına denk gelir
    @Binding var sira: Int
    @Binding var kip: Kip
    let oranlar: [CGFloat]
    @State var yazi: String? = nil
    @State var kaydediyor = false
    @State var klavye = false

    var body: some View {
        ZStack {
            Color.black
            ProgressView().tint(.white)
            YakinCanli(ekran: sira, etkin: evre == .active, oran: oranlar.indices.contains(sira) ? oranlar[sira] : 16 / 9, buyuk: true, kip: kip, klavye: $klavye, hata: { yazi = $0 })
            if let yazi {
                Text(yazi).font(.subheadline.weight(.semibold)).foregroundColor(.white).padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Color.black.opacity(0.75), in: Capsule()).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 24).allowsHitTesting(false)
            }
            if !klavye { VStack(spacing: boyutu == .compact ? 2 : 10) {  // klavye açıkken yer dar; yanda 7 düğme 375 birime sığmalı
                dugme("xmark", "Küçült") { kapat() }
                Spacer()
                Menu {
                    Picker("Dokununca", selection: $kip) { ForEach(Kip.allCases, id: \.self) { Label($0.rawValue, systemImage: $0.simge).tag($0) } }
                } label: { simge(kip.simge) }.accessibilityLabel("Dokununca: " + kip.rawValue)
                dugme("keyboard", "Klavye") { klavye = true }
                dugme("rotate.right", "Çevir") { Temsilci.cevir(Temsilci.yatay ? .portrait : .landscape) }
                if oranlar.count > 1 { dugme("rectangle.on.rectangle", "Öteki ekran") { sira = (sira + 1) % oranlar.count } }
                KayitDugmesi(ekran: sira, buyuk: true) { soyle($0) }
                dugme("square.and.arrow.down", "Kaydet") { kaydet() }.disabled(kaydediyor)
            }.padding(.vertical, boyutu == .compact ? 6 : 64).padding(.trailing, 14).frame(maxWidth: .infinity, alignment: .trailing) }
        }
        .ignoresSafeArea(.container)  // klavye açılınca görüntü üstüne sığar
        .background(Color.black.ignoresSafeArea())
        .persistentSystemOverlays(.hidden).statusBarHidden()
        .onAppear {
            EkranAcik.ayarla("ekran", true)  // bakarken telefon kendini kilitlemesin
            Temsilci.serbest()
        }
        .onDisappear {
            EkranAcik.ayarla("ekran", false)
            Temsilci.cevir(.portrait)
        }
        .tazelenir(aralik: 3) {
            let engel = await m.tazele { let _: Ekranlar = try await Baglanti.al("ekran") }
            if !kaydediyor { yazi = engel ?? (m.kopuk ? "Bilgisayara ulaşılamıyor" : nil) }
        }
    }

    private func dugme(_ simge: String, _ ad: String, _ is_: @escaping () -> Void) -> some View {
        Button(action: is_) { self.simge(simge) }.accessibilityLabel(ad)
    }

    private func simge(_ ad: String) -> some View {
        Image(systemName: ad).font(.system(size: 18, weight: .semibold)).foregroundColor(.white).frame(width: 48, height: 48)
            .background(Color.black.opacity(0.55), in: Circle()).overlay(Circle().stroke(Color.white.opacity(0.25)))
    }

    private func soyle(_ s: String) {
        kaydediyor = true
        yazi = s
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            yazi = nil
            kaydediyor = false
        }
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
